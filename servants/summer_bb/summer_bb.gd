extends Node

var default_stats = {
	"hp": 26,
	"servant_class": "Moon Cancer",
	"ideology": ["Chaotic", "Evil"],
	"attribute": "Earth",
	"attack_range": 2,
	"gender": "Female",
	"attack_power": 3,
	"strength": "C",
	"agility": "C",
	"endurance": "C",
	"luck": "EX",
	"magic": {"Rank": "A++", "Power": 0, "Resistance": 7},
	"traits": [
		"Costume-Owning",
		"Divine Spirit",
		"Divinity",
		"Existence Outside the Domain",
		"Giant",
		"Goddess Servant",
		"Immune to Pigify",
		"Mechanical",
		"Non-Hominidae Servant",
		"Sakura Series",
		"Servant",
		"Summer Mode Servant",
		"Super Large",
		"Weak to Enuma Elish"
	]
}

var passive_skills = [
	{
		"Display Name": "Existence Outside the Domain",
		"Name": "Nullify Buff",
		"Type": "Status",
		"Types": ["Class Skill"],
		"Types To Block": ["Buff Decrease Damage"]
	},
	{
		"Name": "Debuff Immune",
		"Display Name": "The One Who Swallows the Earth",
		"Type": "Status",
		"Types To Block": ["Buff Burn"]
	},
	{
		"Name": "Buff In Range",
		"Display Name": "Goddess' Essence",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Trigger": "Turns Dividable By Power",
		"Power": 2,
		"Effect On Trigger": {
			"Buffs": [
				{"Name": "NP Charge", "Power": 1}
			],
			"Cast": "All Allies In Range Except Self",
			"Cast Range": 2
		}
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 5,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 3, "Power": 3},
					{"Name": "Critical Hit Rate Up", "Duration": 3, "Crit Chances": [1, 6]}
				],
				"Cast": "Self"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 7,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 3},
					{"Name": "Heal", "Power": 8},
					{"Name": "NP Strength Up X", "Duration": 3, "Power": 2},
					{"Name": "Evade", "Power": 1}
				],
				"Cast": "Self"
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
					{"Name": "Faceless Moon", "Duration": 3}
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
					{
						"Name": "Field Manipulation",
						"Amount": 3,
						"Range": 3,
						"Config": {
							"Stats Up By": 1,
							"Duration": 4,
							"Additional": null
						}
					}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"CCC": {
		"Rank": "EX",
		"Description ID": "CCC",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "All Enemies In Range",
				"Range": 4,
				"Damage": 5,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 2}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "All Enemies In Range",
				"Range": 4,
				"Damage": 10,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 4}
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
		"First Skill": "Самомодификация (Любовь): EX - Увеличивает свою силу на 3 и шанс крита (1 и 6 на втором кубике) на три хода. (Куллдаун - 5)",
		"Second Skill": "Aurea Pork Poculum: EX - Заряжает шкалу фантазма на 3, лечит 8 ОЗ, удваивает урон своего фантазма на 3 хода и даёт 1 уклонение. (Куллдаун - 7)",
		"Third Skill": "Безликая Луна: EX - Запоминает последний бросок кубиков БиБи. На протяжении трёх ходов будет выпадать только этот результат. (Куллдаун - 8)",
		"Class Skill 1": "Создание Территории: Захватывает или блокирует до 3 клеток в радиусе 3 на 4 хода. На захваченных клетках все характеристики БиБи повышаются на 1 ранг. (Куллдаун - 8)",
		"CCC": "Cursed Cutting Crater (CCC): Наносит 5 урона всем врагам в радиусе 4 клеток и снижает их шкалу фантазма на 2.\nОверчардж: Наносит 10 урона и снижает шкалу фантазма врагов на 4."
	},
	"en": {
		"First Skill": "Self-Modification (Love): EX - Increases own ATK by 3 and Critical Hit Rate Up (1 and 6 on crit die) for three turns. (Cooldown - 5)",
		"Second Skill": "Aurea Pork Poculum: EX - Charges own NP by 3, heals 8 HP, doubles own NP damage for 3 turns, and grants 1 Evade. (Cooldown - 7)",
		"Third Skill": "Faceless Moon: EX - Locks BB's last dice roll for three turns. (Cooldown - 8)",
		"Class Skill 1": "Territory Creation: Captures or blocks up to 3 cells within range 3 for 4 turns. Captured cells raise all of BB's stats by 1 rank while standing on them. (Cooldown - 8)",
		"CCC": "Cursed Cutting Crater (CCC): Deals 5 damage to all enemies within 4 cells and drains 2 NP.\nOvercharge: Deals 10 damage and drains 4 NP."
	}
}