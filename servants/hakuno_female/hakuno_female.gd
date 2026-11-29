extends Node

var default_stats = {
	"hp": 26,
	"servant_class": "Moon Cancer",
	"ideology": ["Neutral", "Good"],
	"gender": "Female",
	"attack_range": 3,
	"attack_power": 3,
	"attribute": "Human",
	"strength": "C",
	"agility": "B-",
	"endurance": "C",
	"luck": "B",
	"magic": {"Rank": "B+", "Power": 0, "Resistance": 4},
	"traits": [
		"Enuma Elish Nullification",
		"Hominidae Servant",
		"Humanoid",
		"Loved One",
		"Mechanical",
		"Servant"
	]
}

var passive_skills = [
	{
		"Name": "Code Cast",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Power": 1
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 7,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Choose Buff": {
					"Evade": {
						"Buffs": [
							{
								"Name": "Evade gain on Attack",
								"Trigger": "Success Attack",
								"Types": ["Buff Positive Effect"],
								"Total Trigger Uses": 3,
								"Effect On Trigger": {
									"Buffs": [
										{"Name": "Evade", "Power": 1}
									],
									"Cast": "Self"
								},
								"Duration": 3,
								"Power": 1
							}
						],
						"Cast": "Self",
						"Description ID": "Evade Buff First Skill"
					},
					"NP Up": {
						"Buffs": [
							{
								"Name": "NP gain on Attack",
								"Trigger": "Success Attack",
								"Types": ["Buff Positive Effect"],
								"Effect On Trigger": {
									"Buffs": [
										{"Name": "NP Charge", "Power": 1}
									],
									"Cast": "Self"
								},
								"Duration": 3,
								"Power": 1
							}
						],
						"Cast": "Self",
						"Description ID": "NP Gain Buff First Skill"
					},
					"Crit Up": {
						"Buffs": [
							{
								"Name": "Crit gain on Attack",
								"Trigger": "Success Attack",
								"Types": ["Buff Positive Effect"],
								"Effect On Trigger": {
									"Buffs": [
										{"Name": "Critical Hit Rate Up", "Duration": 1, "Crit Chances": [1, 3, 6]}
									],
									"Cast": "Self"
								},
								"Duration": 3,
								"Power": 1
							}
						],
						"Cast": "Self",
						"Description ID": "Crit Buff First Skill"
					}
				}
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "EX",
		"Cooldown": 0,
		"Description ID": "Second Skill",
		"Consume Action": false,
		"Cost": {"Currency": "NP", "Amount": 1},
		"Effect": [
			{
				"Buffs": [
					{"Name": "Additional Move", "Power": 1}
				],
				"Cast": "Self"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "B+",
		"Cooldown": 7,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 2},
					{"Name": "ATK Up X Against Trait", "Duration": 3, "Power": 2, "Trait": "Divinity"}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Void Record": {
		"Rank": "EX",
		"Description ID": "Void Record",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Bomb",
				"Range": 999,
				"AOE_Range": 3,
				"Damage": 4,
				"Pierce Tier": 5,
				"effect_on_success_attack": [
					{
						"Buffs": [
							{"Name": "Paralysis", "Duration": 1}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Bomb",
				"Range": 999,
				"AOE_Range": 3,
				"Damage": 8,
				"Pierce Tier": 5,
				"effect_on_success_attack": [
					{
						"Buffs": [
							{"Name": "Paralysis", "Duration": 1}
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
		"First Skill": "Даёт на выбор один бафф из трёх на три хода:\nЕсли Хакуно успешно проводит атаку, получает уклонение от одной атаки (до 3 раз).\nЕсли Хакуно успешно проводит атаку, Шкала Фантазма увеличивается на два очка вместо одного.\nЕсли Хакуно успешно проводит атаку, следующая атака получает повышенный шанс крита (1, 3 и 6 на втором кубике). (Куллдаун - 7)",
		"Second Skill": "Позволяет остановить время в рамках хода Хакуно. Хакуно может пожертвовать 1 очко фантазма, чтобы добавить себе 1 дополнительный шаг. (Куллдаун - 0, НЕ ТРАТИТ ДЕЙСТВИЙ)",
		"Third Skill": "Заряжает свою Шкалу Фантазма на 2 очка и увеличивает силу вдвое против противников с Божественностью на 3 хода. (Куллдаун - 7)",
		"Void Record": "Недействительная Запись - Лунный Якорь: Наносит 4 урона одному противнику в любом радиусе и всем противникам в радиусе 3 клеток от него. При попадании цель парализуется на 1 ход. Игнорирует абсолютно любую защиту (включая Anti-Purge Defense / Авалон), но не пробивает уклонения.\nОверчардж: Наносит 8 урона по тем же правилам.",
		"Evade Buff First Skill": "При успешной атаке получает 1 уклонение (до 3 срабатываний за 3 хода).",
		"NP Gain Buff First Skill": "При успешной атаке получает дополнительно +1 к Шкале Фантазма (3 хода).",
		"Crit Buff First Skill": "При успешной атаке следующая атака получает шанс крита на 1, 3 и 6 на втором кубике (3 хода)."
	},
	"en": {
		"First Skill": "Choose one of three buffs for 3 turns:\nOn successful attack, gain 1 Evade (up to 3 times).\nOn successful attack, gain +1 extra NP.\nOn successful attack, gain Critical Hit Rate Up (1, 3, and 6 on crit die) for next attack. (Cooldown - 7)",
		"Second Skill": "Sacrifice 1 NP to gain +1 additional move. (Cooldown - 0, DOES NOT CONSUME ACTION)",
		"Third Skill": "Charges own NP gauge by 2 and doubles ATK against Divinity enemies for 3 turns. (Cooldown - 7)",
		"Void Record": "Void Record - Lunar Anchor: Deals 4 damage to one enemy anywhere and all enemies within 3 cells of them. On hit, inflicts Paralysis for 1 turn. Ignores absolutely all defense (including Anti-Purge Defense / Avalon), but cannot pierce Evade.\nOvercharge: Deals 8 damage with the same rules.",
		"Evade Buff First Skill": "Gain 1 Evade on successful attack (up to 3 times over 3 turns).",
		"NP Gain Buff First Skill": "Gain +1 extra NP on successful attack (3 turns).",
		"Crit Buff First Skill": "Gain Critical Hit Rate Up (1, 3, 6) on successful attack (3 turns)."
	}
}