extends Node

var default_stats = {
	"hp": 22,
	"servant_class": "Rider",
	"ideology": ["Chaotic", "Evil"],
	"gender": "Female",
	"attribute": "Earth",
	"attack_range": 1,
	"attack_power": 1,
	"strength": "E",
	"agility": "B",
	"endurance": "E",
	"luck": "EX",
	"magic": {"Rank": "C", "Power": 0, "Resistance": 3},
	"traits": [
		"Costume-Owning",
		"Hominidae Servant",
		"Humanoid",
		"King",
		"Riding",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish"
	]
}

var passive_skills = [
	{
		"Name": "Temptation",
		"Type": "Status",
		"Types": ["Buff Positive Effect"],
		"Trigger": "Total Kill",
		"Effect On Trigger": {
			"Buffs": [
				{"Name": "Attacking Phantasm Absorb", "Power": 1}
			],
			"Cast": "Trigger Initiator"
		}
	},
	{
		"Name": "Riding",
		"Rank": "A",
		"Type": "Status"
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 6,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Debuff Immune", "Duration": 3},
					{
						"Name": "Restore HP Each Turn",
						"Duration": 3,
						"Trigger": "End Turn",
						"Effect On Trigger": {
							"Buffs": [{"Name": "Heal", "Power": 2}],
							"Cast": "Self"
						}
					},
					{
						"Name": "Restore NP Each Turn",
						"Duration": 3,
						"Trigger": "End Turn",
						"Effect On Trigger": {
							"Buffs": [{"Name": "NP Charge", "Power": 1}],
							"Cast": "Self"
						}
					}
				],
				"Cast": "Self"
			},
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 2}
				],
				"Cast": "All Allies",
				"Cast Condition": {
					"Condition": "Any",
					"Gender": ["Male"],
					"Trait": ["Fae"]
				}
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 6,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Power": 2, "Duration": 3}
				],
				"Cast": "All Allies"
			},
			{
				"Buffs": [
					{"Name": "ATK Up", "Power": 3, "Duration": 3}
				],
				"Cast": "All Allies",
				"Cast Condition": {
					"Condition": "Any",
					"Gender": ["Male"]
				}
			},
			{
				"Buffs": [
					{"Name": "Heal", "Power": 5}
				],
				"Cast": "Self"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "C",
		"Cooldown": 6,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Charm",
						"Duration": 1,
						"Cast Condition": {
							"Condition": "Any",
							"Gender": ["Male"]
						},
						"Types": ["Buff Negative Effect", "Buff Mental Effect", "Buff Charm", "Buff Charm Female", "Buff Immobilize"]
					},
					{"Name": "Def Down", "Duration": 3, "Power": 4}
				],
				"Cast": "Single Enemie"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "C",
		"Cooldown": 0,
		"Description ID": "Class Skill 1",
		"Effect": [
			{
				"Choose Buff": {
					"Warrior": {
						"Buffs": [
							{
								"Name": "Summon",
								"Summon Name": "warrior",
								"Servant Data Location": "Sub",
								"Can Be Played": true,
								"Can Attack": true,
								"Limit Group": "medb_army",
								"Move Points": 1,
								"Attack Points": 1,
								"Limit": 6
							}
						],
						"Cost": {"Currency": "HP", "Amount": 2},
						"Cast": "Self",
						"Description ID": "Warrior Summon"
					},
					"Druid": {
						"Buffs": [
							{
								"Name": "Summon",
								"Summon Name": "druid",
								"Servant Data Location": "Sub",
								"Can Be Played": true,
								"Can Attack": true,
								"Limit Group": "medb_army",
								"Move Points": 1,
								"Attack Points": 1,
								"Limit": 6
							}
						],
						"Cost": {"Currency": "HP", "Amount": 3},
						"Cast": "Self",
						"Description ID": "Druid Summon"
					}
				}
			}
		]
	}
}

var phantasms = {
	"Chariot My Love": {
		"Rank": "A",
		"Description ID": "Chariot My Love",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Single In Range",
				"Range": 4,
				"Damage": 5,
				"Phantasm Buffs": [
					{"Name": "ATK Up X Against Gender", "Gender": "Male", "Power": 2}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{
								"Name": "Disable Resistance For Buff",
								"Duration": 3,
								"Types": ["Buff Mental Effect"]
							}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Single In Range",
				"Range": 4,
				"Damage": 10,
				"Phantasm Buffs": [
					{"Name": "ATK Up X Against Gender", "Gender": "Male", "Power": 2}
				],
				"effect_after_attack": [
					{
						"Buffs": [
							{
								"Name": "Disable Resistance For Buff",
								"Duration": 5,
								"Types": ["Buff Mental Effect"]
							}
						],
						"Cast": "Phantasm Attacked"
					}
				]
			}
		}
	},
	"My Red Mead: My Dear Honey Wine": {
		"Rank": "C",
		"Description ID": "My Red Mead: My Dear Honey Wine",
		"Overcharges": {
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Buff Granting",
				"Range": 0,
				"Damage": 0,
				"Effect": [
					{
						"Buffs": [
							{"Name": "Charm", "Duration": 1},
							{"Name": "Attack Restrict Against Player", "Duration": 6}
						],
						"Cast": "Single Enemie",
						"Cast Condition": {
							"Condition": "Any",
							"Gender": ["Male"]
						}
					}
				]
			}
		}
	},
	"Conchobar My Love": {
		"Rank": "C",
		"Description ID": "Conchobar My Love",
		"Overcharges": {
			"Default": {
				"Cost": 5,
				"Attack Type": "Buff Granting",
				"Range": 0,
				"Damage": 0,
				"Effect": [
					{
						"Buffs": [
							{"Name": "Dice +", "Action": "Evade", "Duration": 3, "Power": 1},
							{"Name": "Dice Reroll", "Action": "Evade", "Duration": 3, "Power": 1}
						],
						"Cast": "Self"
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Великолепное Тело: A+ - Даёт себе иммунитет к дебаффам, регенерацию 2 ОЗ/ход и +1 НФ/ход на 3 хода. Заряжает Фантазм союзникам-мужчинам и феям на 2 очка. (Куллдаун - 6)",
		"Second Skill": "Королевская дисциплина: A - Увеличивает силу себе и союзникам на 2 очка (мужчинам дополнительно +3) на 3 хода и восстанавливает себе 5 ОЗ. (Куллдаун - 6)",
		"Third Skill": "Мой красный мёд: C - Очаровывает одного противника-мужчину на 1 ход и понижает его защиту на 4 очка на 3 хода. (Куллдаун - 6)",
		"Class Skill 1": "Королевская Кровь: Призыв кельтского воина (цена 2 ОЗ: 2 ОЗ, 2 АТК) или друида (цена 3 ОЗ: 2 ОЗ, 3 маг. АТК). Без куллдауна. Максимум 6.",
		"Warrior Summon": "Потратить 2 ОЗ и призвать кельтского воина (2 ОЗ, 2 физ. АТК).",
		"Druid Summon": "Потратить 3 ОЗ и призвать друида (2 ОЗ, 3 маг. АТК).",
		"Chariot My Love": "Колесница Моя Любовь: Наносит 5 урона одному врагу в радиусе 4 клеток (x2 по мужчинам) и отключает сопротивление ментальным дебаффам на 3 хода.\nОверчардж: Наносит 10 урона (x2 по мужчинам) и отключает сопротивление на 5 ходов.",
		"My Red Mead: My Dear Honey Wine": "Мой красный мёд (только Оверчардж, 12 НФ): Очаровывает одного противника-мужчину на 1 ход и запрещает ему атаковать Медб на 6 ходов.",
		"Conchobar My Love": "Конхобар, любовь моя (5 НФ): На 3 хода даёт +1 к броску уклонения и возможность 1 раз перебросить кубик при уклонении."
	},
	"en": {
		"First Skill": "Golden Rule (Body): A+ - Grants self Debuff Immunity, 2 HP regen/turn, and +1 NP/turn for 3 turns. Charges NP by 2 for Male and Fae allies. (Cooldown - 6)",
		"Second Skill": "Queen's Discipline: A - Grants +2 ATK to all allies (extra +3 ATK to Male allies) for 3 turns and heals self by 5 HP. (Cooldown - 6)",
		"Third Skill": "Alluring Nightingale: C - Charms one Male enemy for 1 turn and reduces their DEF by 4 for 3 turns. (Cooldown - 6)",
		"Class Skill 1": "Royal Blood: Summon a Celtic Warrior (2 HP cost: 2 HP, 2 ATK) or Druid (3 HP cost: 2 HP, 3 Magic ATK). No cooldown. Max 6.",
		"Warrior Summon": "Spend 2 HP to summon a Celtic Warrior (2 HP, 2 physical ATK).",
		"Druid Summon": "Spend 3 HP to summon a Druid (2 HP, 3 magical ATK).",
		"Chariot My Love": "Chariot My Love: Deals 5 damage to one enemy within 4 cells (x2 vs Male) and disables mental debuff resistance for 3 turns.\nOvercharge: Deals 10 damage (x2 vs Male) and disables resistance for 5 turns.",
		"My Red Mead: My Dear Honey Wine": "My Red Mead (Overcharge only, 12 NP): Charms one Male enemy for 1 turn and forbids them from attacking Medb for 6 turns.",
		"Conchobar My Love": "Conchobar My Love (5 NP): For 3 turns, grants +1 to Evade dice rolls and 1 Evade dice reroll."
	}
}