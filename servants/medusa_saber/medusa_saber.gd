extends Node

var default_stats = {
	"hp": 26,
	"servant_class": "Saber",
	"ideology": ["Chaotic", "Neutral"],
	"gender": "Female",
	"attack_range": 1,
	"attack_power": 6,
	"strength": "A+",
	"agility": "C",
	"attribute": "Earth",
	"endurance": "C",
	"luck": "E",
	"magic": {"Rank": "A", "Power": 0, "Resistance": 5},
	"traits": [
		"Divine Spirit",
		"Divinity",
		"Humanoid",
		"Non-Hominidae Servant",
		"Riding",
		"Serpent",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish"
	]
}

var passive_skills = [
	{
		"Name": "Magic Resistance",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Power": 0
	},
	{
		"Name": "Riding",
		"Type": "Status"
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "B",
		"Cooldown": 7,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Paralysis", "Duration": 1}
				],
				"Cast": "Single Enemie In Range",
				"Cast Range": 3
			},
			{
				"Buffs": [
					{"Name": "Dice +", "Action": "Attack", "Power": 1, "Duration": 3},
					{
						"Name": "Poison On Attack",
						"Trigger": "Success Attack",
						"Types": ["Buff Positive Effect"],
						"Effect On Trigger": {
							"Buffs": [
								{
									"Name": "Poison",
									"Duration": 5,
									"Power": 1,
									"Trigger": "End Turn",
									"Effect On Trigger": "Take Damage By Power"
								}
							],
							"Cast": "Trigger Initiator"
						},
						"Duration": 3,
						"Power": 1
					}
				],
				"Cast": "Self"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 7,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 3},
					{"Name": "ATK Up X Against Trait", "Duration": 3, "Power": 2, "Trait": "Demonic"}
				],
				"Cast": "Self"
			},
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 3, "Power": 2}
				],
				"Cast": "All Allies"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 8,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Invincible", "Hit Times": 3},
					{"Name": "Debuff Immune", "Duration": 3},
					{"Name": "Critical Hit Rate Up", "Duration": 3, "Crit Chances": [1, 6]}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "B",
		"Cooldown": 8,
		"Description ID": "Class Skill 1",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 3, "Power": 3}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Chrysaor": {
		"Rank": "A",
		"Description ID": "Chrysaor",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Single In Range",
				"Range": 5,
				"Damage": 8,
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Gender", "Gender": "Male", "Power": 3}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{
								"Name": "Roll dice for effect",
								"Buff To Add": [
									{"Name": "Paralysis", "Duration": 1}
								]
							}
						],
						"Cast": "Phantasm Attacked"
					},
					{
						"Buffs": [
							{"Name": "ATK Up X", "Power": 2, "Duration": 0.5}
						],
						"Cast": "All Allies"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Single In Range",
				"Range": 5,
				"Damage": 16,
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Gender", "Gender": "Male", "Power": 6}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{
								"Name": "Roll dice for effect",
								"Buff To Add": [
									{"Name": "Paralysis", "Duration": 1}
								]
							}
						],
						"Cast": "Phantasm Attacked"
					},
					{
						"Buffs": [
							{"Name": "ATK Up X", "Power": 2, "Duration": 0.5}
						],
						"Cast": "All Allies"
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Горгон Брэйкер: B - Парализует одного противника в радиусе 3 клеток на 1 ход, увеличивает точность своих атак (+1 к броску атаки) на 3 хода, а при успешной атаке накладывает Отравление (1 урон в конце хода на 5 ходов). (Куллдаун - 7)",
		"Second Skill": "Демонические Кровеносные Сосуды: A - Заряжает свою Шкалу Фантазма на 3 очка, увеличивает себе и союзникам силу на 2 очка на 3 хода и удваивает свою силу против Демонических целей на 3 хода. (Куллдаун - 7)",
		"Third Skill": "Фактор Хищничества (Богиня Войны): EX - Даёт себе Неуязвимость на 3 атаки, иммунитет к дебаффам на 3 хода и шанс крита (1 и 6 на втором кубике) на 3 хода. (Куллдаун - 8)",
		"Class Skill 1": "Божественность: Увеличивает собственную силу на 3 очка на 3 хода. (Куллдаун - 8)",
		"Chrysaor": "Хрисаор - Наносит 8 урона одному противнику в радиусе 5 клеток (+3 по мужчинам), затем бросает кубик на Паралич и удваивает силу союзников до конца хода.\nОверчардж: Наносит 16 урона (+6 по мужчинам) с теми же эффектами."
	},
	"en": {
		"First Skill": "Gorgon Breaker: B - Paralyzes one enemy within 3 cells for 1 turn, grants +1 to Attack dice rolls for 3 turns, and successful attacks inflict Poison (1 dmg/turn for 5 turns). (Cooldown - 7)",
		"Second Skill": "Demonic Blood Vessels: A - Charges own NP gauge by 3, grants +2 ATK to self and allies for 3 turns, and doubles own ATK vs Demonic enemies for 3 turns. (Cooldown - 7)",
		"Third Skill": "Predation Factor (War Goddess): EX - Grants Invincible (3 hits), Debuff Immunity for 3 turns, and Critical Hit Rate Up (1 and 6 on crit die) for 3 turns. (Cooldown - 8)",
		"Class Skill 1": "Divinity: Increases own ATK by 3 for 3 turns. (Cooldown - 8)",
		"Chrysaor": "Chrysaor - Deals 8 damage to one enemy within 5 cells (+3 vs Male), rolls dice to inflict Paralysis (1 turn), and doubles allies' ATK until end of turn.\nOvercharge: Deals 16 damage (+6 vs Male) with the same effects."
	}
}