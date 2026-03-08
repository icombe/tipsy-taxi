extends CanvasLayer

@export var bar_path: NodePath
@export var value_label_path: NodePath

@onready var _bar: ProgressBar = get_node_or_null(bar_path)
@onready var _value_label: Label = get_node_or_null(value_label_path)

func _ready() -> void:
	if _bar:
		_bar.min_value = 0.0
		_bar.max_value = 100.0

	GlobalActions.impairment_changed.connect(_on_impairment_changed)
	set_impairment_percent(GlobalActions.impairment_percent)

func _exit_tree() -> void:
	if GlobalActions.impairment_changed.is_connected(_on_impairment_changed):
		GlobalActions.impairment_changed.disconnect(_on_impairment_changed)

func set_impairment_percent(percent: float) -> void:
	var clamped_percent := clampf(percent, 0.0, 100.0)

	if _bar:
		_bar.value = clamped_percent

	if _value_label:
		_value_label.text = "%d%%" % int(round(clamped_percent))

func _on_impairment_changed(percent: float, _multiplier: float) -> void:
	set_impairment_percent(percent)
