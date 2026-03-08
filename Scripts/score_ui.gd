extends CanvasLayer

@onready var score_label = $ScoreLabel

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Connect signal 
	ScoreManager.connect("score_updated", _on_score_updated)
	# Display
	_on_score_updated(ScoreManager.score)

func _on_score_updated(new_score):
	score_label.text = "Score: %06d" % new_score
