extends Node

var default_stats = {
	"hp": 26,
	"servant_class": "Rider",
	"ideology": ["Chaotic", "Good"],
	"gender": "Female",
	"attack_range": 1,
	"attack_power": 3,
	"strength": "C",
	"attribute": "Earth",
	"agility": "A+",
	"endurance": "B",
	"luck": "A",
	"magic": {"Rank": "B", "Power": 0, "Resistance": 5},
	"traits": [
		"Artoria Face",
		"Dragon",
		"Hominidae Servant",
		"Humanoid",
		"Round Table Knight",
		"Servant",
		"Seven Knights Servant",
		"Summer Mode Servant",
		"Weak to Enuma Elish"
	]
}

var passive_skills = [
	{
		"Name": "Riding",
		"Display Name": "Surfing",
		"Type": "Status"
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 5,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 3, "Power": 3}
				],
				"Cast": "Self"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 7,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Evade", "Duration": 1.5},
					{"Name": "Critical Hit Rate Up", "Duration": 3, "Crit Chances": [1, 6]}
				],
				"Cast": "Self"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 7,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Guts", "Duration": 3, "HP To Recover": 2},
					{"Name": "NP Charge", "Power": 2}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Prydwen Tube Riding": {
		"Rank": "A",
		"Description ID": "Prydwen Tube Riding",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Dash",
				"Range": 6,
				"Damage": 7,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 1}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Dash",
				"Range": 6,
				"Damage": 14,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 2}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Серулеанская поездка: A - Увеличивает свою силу на 3 очка на три хода. (Куллдаун - 5)",
		"Second Skill": "Сальто родео: A+ - Даёт себе гарантированное уклонение до конца следующего хода и повышает шанс крита (1 и 6 на втором кубике) на три хода. (Куллдаун - 7)",
		"Third Skill": "Вечное лето: EX - Даёт себе Воскрешение (Guts, 2 ОЗ) на три хода и заряжает шкалу фантазма на 2 очка. (Куллдаун - 7)",
		"Prydwen Tube Riding": "Катание верхом на Prydwen: Делает рывок на 6 клеток, нанося 7 урона всем пересечённым противникам и снимая с них 1 очко фантазма.\nОверчардж: Делает рывок на 6 клеток, нанося 14 урона всем пересечённым противникам и снимая с них 2 очка фантазма."
	},
	"en": {
		"First Skill": "Cerulean Ride: A - Increases own ATK by 3 for three turns. (Cooldown - 5)",
		"Second Skill": "Rodeo Flip: A+ - Grants Evade until the end of next turn and Critical Hit Rate Up (1 and 6 on crit die) for three turns. (Cooldown - 7)",
		"Third Skill": "Endless Summer: EX - Grants Guts (revives with 2 HP) for three turns and charges own NP gauge by 2. (Cooldown - 7)",
		"Prydwen Tube Riding": "Prydwen Tube Riding: Dashes up to 6 cells, dealing 7 damage to all crossed enemies and draining 1 NP from them.\nOvercharge: Dashes up to 6 cells, dealing 14 damage to all crossed enemies and draining 2 NP from them."
	}
}