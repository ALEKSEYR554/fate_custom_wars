extends Resource
class_name BuffType

enum Triggers{
	TurnEnd,
	TurnStart,
	OwnerGettingHit
}

var name:String
var power:float
var duration:float
var type:String
var trigger
var skill_on_trigger

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.
