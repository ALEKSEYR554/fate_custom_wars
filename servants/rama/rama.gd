extends Node

var default_stats = {
	"hp": 28,
	"servant_class": "Saber",
	"ideology": ["Lawful", "Good"],
	"gender": "Male",
	"attribute": "Sky",
	"attack_range": 1,
	"attack_power": 5,
	"strength": "A",
	"agility": "B",
	"endurance": "B",
	"luck": "B",
	"magic": {"Rank": "B", "Power": 0, "Resistance": 4},
	"traits": [
		"Divinity",
		"Hominidae Servant",
		"Humanoid",
		"King",
		"Loved One",
		"Riding",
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
		"Rank": "A",
		"Cooldown": 9,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Critical Strength Up X", "Duration": 1.5, "Power": 3, "Uses": 1}
				],
				"Cast": "Self"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "B",
		"Cooldown": 6,
		"Description ID": "Second Skill",
		"Effect": [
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
		"Cooldown": 6,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Guts", "Duration": 3, "HP To Recover": 8},
					{"Name": "Heal", "Power": 9},
					{"Name": "NP Charge", "Power": 2},
					{"Name": "Critical Hit Rate Up", "Duration": 3, "Crit Chances": [2]}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "A",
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
	"Brahmastra": {
		"Rank": "A",
		"Description ID": "Brahmastra",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Single In Range",
				"Range": 6,
				"Damage": 8,
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Trait", "Trait": "Demonic", "Power": 3}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "Def Down", "Duration": 3, "Power": 2}
						],
						"Cast": "Phantasm Attacked"
					},
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 1}
						],
						"Cast": "Phantasm Attacked",
						"Cast Condition": {
							"Condition": "All",
							"Trait": ["Demonic"]
						}
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Single In Range",
				"Range": 6,
				"Damage": 16,
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Trait", "Trait": "Demonic", "Power": 3}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "Def Down", "Duration": 5, "Power": 2}
						],
						"Cast": "Phantasm Attacked"
					},
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 2}
						],
						"Cast": "Phantasm Attacked",
						"Cast Condition": {
							"Condition": "All",
							"Trait": ["Demonic"]
						}
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Благословение боевых искусств: A - Увеличивает урон критических атак втрое на одну критическую атаку до конца следующего хода. (Куллдаун - 9)",
		"Second Skill": "Харизма: B - Увеличивает силу себе и союзникам на 2 очка на три хода. (Куллдаун - 6)",
		"Third Skill": "Мечта о воссоединении: EX - Даёт себе Guts (воскрешает с 8 ОЗ) на 3 хода, лечит 9 ОЗ, заряжает шкалу фантазма на 2 и даёт шанс крита на 2 на втором кубике на 3 хода. (Куллдаун - 6)",
		"Class Skill 1": "Божественность: Увеличивает собственную силу на 3 очка на 3 хода. (Куллдаун - 8)",
		"Brahmastra": "Брахмастра: Наносит 8 урона одному противнику в радиусе 6 клеток (+3 по Демоническим), понижает защиту на 2 на 3 хода и снимает 1 НФ с Демонических.\nОверчардж: Наносит 16 урона (+3 по Демоническим), понижает защиту на 2 на 5 ходов и снимает 2 НФ с Демонических."
	},
	"en": {
		"First Skill": "Blessing of Martial Arts: A - Triples critical attack damage for 1 critical attack until the end of next turn. (Cooldown - 9)",
		"Second Skill": "Charisma: B - Increases ATK of self and allies by 2 for three turns. (Cooldown - 6)",
		"Third Skill": "Dream of Reunion: EX - Grants Guts (8 HP) for 3 turns, heals 9 HP, charges NP by 2, and grants Critical Hit Rate Up (2 on crit die) for 3 turns. (Cooldown - 6)",
		"Class Skill 1": "Divinity: Increases own ATK by 3 for 3 turns. (Cooldown - 8)",
		"Brahmastra": "Brahmastra: Deals 8 damage to one enemy within 6 cells (+3 vs Demonic), lowers DEF by 2 for 3 turns, and drains 1 NP from Demonic targets.\nOvercharge: Deals 16 damage (+3 vs Demonic), lowers DEF by 2 for 5 turns, and drains 2 NP from Demonic targets."
	}
}