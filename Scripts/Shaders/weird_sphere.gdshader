shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, depth_test_disabled;

uniform sampler2D screen_texture: hint_screen_texture;

// Sphere parameters (for tinting)
group_uniforms render;
uniform vec4 sphere_color: source_color = vec4(0.0, 0.0, 0.0, 0.0);

// Wave and chromatic aberration parameters
group_uniforms effects;
uniform float wave_amplitude: hint_range(0.0, 1) = 0.006;  
uniform float wave_frequency: hint_range(0.0, 20.0) = 19.397;  
uniform float wave_speed: hint_range(0.0, 10.0) = 3.618;  
uniform float chroma_amount: hint_range(0.0, 1.0) = 1.0; 

// Star field parameters 
group_uniforms stars;
uniform bool stars_enabled = true;      
uniform float star_field_scale: hint_range(1.0, 50.0) = 4.377;  
uniform float star_size: hint_range(0.001, 0.05) = 0.008;      
uniform float star_intensity: hint_range(0.0, 1.0) = 1.0;     
uniform float star_axis_speed: hint_range(0.0, 0.5) = 0.051;  
uniform int star_move_mode: hint_range(0, 3) = 1;  

// Double vision parameters
group_uniforms double;
uniform float double_offset: hint_range(0.0, 0.1) = 0.1;
uniform float double_angle: hint_range(0.0, 6.28318) = 0.0;
uniform float double_intensity: hint_range(0.0, 1.0) = 0.5;
uniform float effect_opacity: hint_range(0.0, 1.0) = 0.7;

group_uniforms blur;
uniform float blur_amount: hint_range(0.0, 1) = 0.004;
uniform int blur_samples: hint_range(1, 8) = 4;

// Helper function for random number generation.
float random(vec2 st) {
    return fract(sin(dot(st, vec2(12.9898, 78.233))) * 43758.5453123);
}

vec3 blur_sample_chromatic(
    sampler2D tex,
    vec2 uv_r,
    vec2 uv_g,
    vec2 uv_b,
    vec2 dir,
    float amount,
    int samples
) {
    float r = 0.0;
    float g = 0.0;
    float b = 0.0;
    float total = 0.0;

    for (int i = -samples; i <= samples; i++) {
		if (i == 0) continue;
        float t = float(i) / float(samples);
        float weight = 1.0 - abs(t);
        vec2 offset = dir * t * amount;

        r += texture(tex, uv_r + offset).r * weight;
        g += texture(tex, uv_g + offset).g * weight;
        b += texture(tex, uv_b + offset).b * weight;

        total += weight;
    }

    return vec3(r, g, b) / total;
}

void fragment() {
    // Apply wave distortion
    vec2 wave_offset = vec2(
        sin(SCREEN_UV.y * wave_frequency + TIME * wave_speed),
        sin(SCREEN_UV.x * wave_frequency + TIME * wave_speed)
    ) * wave_amplitude;
    
    vec2 distorted_uv = SCREEN_UV + wave_offset;
    
    // Chromatic aberration: offset red and blue channels.
    vec2 red_uv   = distorted_uv + wave_offset * chroma_amount;
    vec2 blue_uv  = distorted_uv - wave_offset * chroma_amount;
    vec2 green_uv = distorted_uv;
    
// Double vision direction
vec2 dv_dir = vec2(cos(double_angle), sin(double_angle)) * double_offset;

// Blur direction (perpendicular looks nice)
vec2 blur_dir = vec2(-dv_dir.y, dv_dir.x);

// --- FIRST SAMPLE ---
vec2 red_uv_1   = red_uv   + dv_dir;
vec2 green_uv_1 = green_uv + dv_dir;
vec2 blue_uv_1  = blue_uv  + dv_dir;

float r1 = texture(screen_texture, red_uv_1).r;
float g1 = texture(screen_texture, green_uv_1).g;
float b1 = texture(screen_texture, blue_uv_1).b;

//vec3 col1 = vec3(r1, g1, b1);
// --- FIRST EYE (blurred) ---
vec3 col1 = blur_sample_chromatic(
    screen_texture,
    red_uv_1,
    green_uv_1,
    blue_uv_1,
    blur_dir,
    blur_amount,
    blur_samples
);

// --- SECOND SAMPLE ---
vec2 red_uv_2   = red_uv   - dv_dir;
vec2 green_uv_2 = green_uv - dv_dir;
vec2 blue_uv_2  = blue_uv  - dv_dir;

float r2 = texture(screen_texture, red_uv_2).r;
float g2 = texture(screen_texture, green_uv_2).g;
float b2 = texture(screen_texture, blue_uv_2).b;

//vec3 col2 = vec3(r2, g2, b2);
// --- SECOND EYE (blurred) ---
vec3 col2 = blur_sample_chromatic(
    screen_texture,
    red_uv_2,
    green_uv_2,
    blue_uv_2,
    blur_dir,
    blur_amount,
    blur_samples
);

// Blend the two images
//vec3 doubled = max(col1, col2);
vec3 doubled = clamp(col1 + col2, 0.0, 1.0);

// Blend with original (intensity control)
//vec3 original = vec3(
    //texture(screen_texture, red_uv).r,
    //texture(screen_texture, green_uv).g,
    //texture(screen_texture, blue_uv).b
//);
//
//vec3 final_scene = mix(original, doubled, double_intensity);

vec3 final_scene = doubled;

vec4 scene_color = vec4(final_scene, 1.0);
    
    // Mix the scene color with the sphere tint.
    vec3 final_color = mix(scene_color.rgb, sphere_color.rgb, sphere_color.a);

    // Star Field Generation
    float star_accum = 0.0;
    if (stars_enabled) {
        vec2 moving_uv = UV;

        // Compute an offset based on the movement mode.
        vec2 offset = vec2(0.0);
        if (star_move_mode == 0) {
            offset = vec2(0.0, TIME * star_axis_speed);
        } else if (star_move_mode == 1) {
            offset = vec2(TIME * star_axis_speed, 0.0);
        } else if (star_move_mode == 2) {
            offset = vec2(TIME * star_axis_speed, TIME * star_axis_speed);
        } else if (star_move_mode == 3) {
            offset = vec2(sin(TIME * star_axis_speed * 1.3),
                          cos(TIME * star_axis_speed * 1.7));
        }
        
        // Apply the offset and wrap the UV coordinates.
        moving_uv += offset;
        moving_uv = fract(moving_uv);

        // Create a grid over the moving UV space.
        vec2 grid_uv = moving_uv * star_field_scale;
        vec2 id = floor(grid_uv);
        vec2 f = fract(grid_uv) - 0.5;  // Center each grid cell.
        
        // Loop over neighboring grid cells to ensure seamless transitions.
        for (int j = -1; j <= 1; j++) {
            for (int i = -1; i <= 1; i++) {
                vec2 neighbor = vec2(float(i), float(j));
                vec2 cell_id = id + neighbor;
                
                // Determine a fixed random star position within this grid cell.
                vec2 star_pos = vec2(random(cell_id), random(cell_id * 1.3)) - 0.5;
                
                // Compute the distance from the fragment (within the cell) to the star.
                float d = length(f - star_pos);
                // Use smoothstep for soft star edges.
                float star = (1.0 - smoothstep(star_size * 0.5, star_size, d));
                star_accum += star;
            }
        }
        star_accum = clamp(star_accum, 0.0, 1.0);
    }

    // Blend the stars into the final color.
    final_color = mix(final_color, vec3(1.0), star_intensity * star_accum);
    
    ALBEDO = final_color;
    ALPHA  = clamp(effect_opacity, 0.0, 1.0);
}
