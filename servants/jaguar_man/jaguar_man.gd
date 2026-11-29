extends Node

var default_stats = {
	"hp": 26,
	"servant_class": "Lancer",
	"ideology": ["Chaotic", "Balanced"],
	"gender": "Female",
	"attribute": "Earth",
	"attack_range": 2,
	"attack_power": 3,
	"strength": "C",
	"agility": "B",
	"endurance": "C",
	"luck": "B",
	"magic": {"Rank": "E", "Power": 0, "Resistance": 1},
	"traits": [
		"Animal Characteristics Servant",
		"Divinity",
		"Hominidae Servant",
		"Humanoid",
		"Living Human",
		"Pseudo-Servant",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish",
		"Wild Beast"
	]
}

var passive_skills = [
	{
		"Name": "ATK Up",
		"Display Name": "Jaguar in Black (Night ATK)",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Power": 1,
		"Condition": {
			"Who To Check": "Self",
			"What To Check": "Time",
			"Exact": ["Night"]
		}
	},
	{
		"Name": "Ignore Evade",
		"Display Name": "Jaguar in Black (Night Pierce)",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Condition": {
			"Who To Check": "Self",
			"What To Check": "Time",
			"Exact": ["Night"]
		}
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
					{"Name": "ATK Up", "Duration": 3, "Power": 1},
					{"Name": "Debuff Immune", "Duration": 3},
					{"Name": "Evade", "Power": 2},
					{"Name": "Critical Hit Rate Up", "Crit Chances": [1, 6], "Duration": 3}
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
					{"Name": "ATK Up", "Power": 2, "Duration": 3}
				],
				"Cast": "Single Allie"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 8,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 2}
				],
				"Cast": "Self"
			},
			{
				"Buffs": [
					{
						"Name": "Nullify Buff",
						"Duration": 5,
						"Types To Block": ["Presence Concealment"]
					}
				],
				"Cast": "All Enemies"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 15,
		"Description ID": "Class Skill 1",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Power": 3, "Duration": 5}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 2": {
		"Type": "Buff Granting",
		"Rank": "E",
		"Cooldown": 5,
		"Description ID": "Class Skill 2",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Madness Enhancement", "Duration": 1, "Power": 2}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Great Death Claw": {
		"Rank": "B",
		"Description ID": "Great Death Claw",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Single In Range",
				"Range": 2,
				"Damage": 6,
				"Phantasm Buffs": [
					{"Name": "Ignore Evade", "Power": 1}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Single In Range",
				"Range": 2,
				"Damage": 12,
				"Phantasm Buffs": [
					{"Name": "Ignore Evade", "Power": 1}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Удар Ягуара: A - Увеличивает силу на 1 очко, даёт иммунитет ко всем дебаффам на 3 хода, 2 уклонения и повышенный шанс крита (1 и 6 на втором кубике) на 3 хода. (Куллдаун - 9)",
		"Second Skill": "Пинок Ягуара: B - Увеличивает себе или союзнику силу на 2 очка на три хода. (Куллдаун - 6)",
		"Third Skill": "Око Ягуара: A+ - Увеличивает свою шкалу Фантазма на 2 очка и не позволяет противникам использовать Сокрытие Присутствия на протяжении пяти ходов. (Куллдаун - 8)",
		"Class Skill 1": "Божественность: A - Увеличивает собственную силу на 3 очка на пять ходов. (Куллдаун - 15)",
		"Class Skill 2": "Безумное Усиление: E - Удваивает силу на один ход, но блокирует навыки (нельзя активировать при активных баффах). (Куллдаун - 5)",
		"Great Death Claw": "Великий Коготь Смерти: Наносит 6 урона одному противнику в радиусе 2 клеток, игнорируя действие уклонения.\nОверчардж: Наносит 12 урона, игнорируя действие уклонения."
	},
	"en": {
		"First Skill": "Jaguar Punch: A - Increases own Attack by 1, grants Debuff Immunity for 3 turns, 2 Evades, and Critical Hit Rate Up (1 and 6 on crit die) for 3 turns. (Cooldown - 9)",
		"Second Skill": "Jaguar Kick: B - Increases self or one ally's Attack by 2 for three turns. (Cooldown - 6)",
		"Third Skill": "Jaguar Eye: A+ - Charges own NP gauge by 2 and prevents enemies from using Presence Concealment for five turns. (Cooldown - 8)",
		"Class Skill 1": "Divinity: A - Increases own Attack by 3 for five turns. (Cooldown - 15)",
		"Class Skill 2": "Madness Enhancement: E - Doubles Attack for one turn, but seals skills (cannot activate while positive buffs are active). (Cooldown - 5)",
		"Great Death Claw": "Great Death Claw - Deals 6 damage to one enemy within 2 cells, ignoring evade action.\nOvercharge: Deals 12 damage, ignoring evade action."
	}
}