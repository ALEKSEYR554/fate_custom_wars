extends Node

var default_stats = {
	"hp": 24,
	"servant_class": "Foreigner",
	"ideology": ["Chaotic", "Neutral"],
	"gender": "Female",
	"attribute": "Human",
	"attack_range": 3,
	"attack_power": 2,
	"strength": "D",
	"agility": "B",
	"endurance": "D",
	"luck": "A",
	"can_magic_attack": true,
	"magic": {"Rank": "B", "Power": 8, "Resistance": 4},
	"traits": [
		"Divinity",
		"Existence Outside the Domain",
		"Hominidae Servant",
		"Humanoid",
		"Servant",
		"Threat to Humanity",
		"Weak to Enuma Elish"
	]
}

var passive_skills = [
	{
		"Display Name": "Existence Outside the Domain",
		"Types": ["Class Skill"],
		"Name": "Nullify Buff",
		"Types To Block": ["Buff Decrease Damage"],
		"Type": "Status"
	},
	{
		"Name": "Space Flight",
		"Types": ["Buff Positive Effect"],
		"Type": "Status",
		"Trigger": "Turn Started",
		"Effect On Trigger": {
			"Buffs": [
				{"Name": "Additional Move", "Power": 3}
			],
			"Cast": "Self",
			"Cast Condition": {
				"Condition": "Any",
				"Field": ["Void", "Space"]
			}
		}
	}
]

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 5,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Evade", "Duration": 1.5},
					{"Name": "NP Charge", "Power": 2}
				],
				"Cast": "Self"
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
					{"Name": "ATK Up", "Duration": 3, "Power": 3},
					{"Name": "Buff Removal Resist", "Duration": 3},
					{"Name": "Debuff Immune", "Duration": 3}
				],
				"Cast": "Self"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 7,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Def Down on Attack",
						"Types": ["Buff Positive Effect"],
						"Duration": 3,
						"Trigger": "Success Attack",
						"Effect On Trigger": {
							"Buffs": [
								{"Name": "Def Down", "Duration": 3, "Power": 2}
							],
							"Cast": "Trigger Initiator"
						}
					},
					{"Name": "Critical Hit Rate Up", "Duration": 3, "Crit Chances": [1, 6]}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Item Creation",
		"Rank": "B",
		"Cooldown": 10,
		"Description ID": "Item Creation",
		"Effect": [
			{
				"Choose Buff": {
					"Defensive Barricades": {
						"Description ID": "Summon Barriers",
						"Replace Value With Dice Result": [
							{
								"What To Replace": "UNIQ_VALUE",
								"Dice Name": "main_dice",
								"Description ID": "Replace Value With Dice Result for Summon Barriers",
								"Calculations": [
									{"Operation": "Add", "Value": 5}
								],
								"Limit Minimum Value": 1,
								"Limit Maximum Value": 20
							}
						],
						"Buffs": [
							{
								"Name": "Summon",
								"Summon Name": "obstacle",
								"Amount": 4,
								"Disappear After Summoner Death": false,
								"Can Be Played": false,
								"Can Attack": false,
								"Can Evade": false,
								"Can Defence": false,
								"Can Parry": false,
								"Move Points": 0,
								"Attack Points": 0,
								"Limit": 10,
								"Servant Data Location": "Sub",
								"Starting Buffs": [
									{"Name": "Maximum HP Set", "Power": "UNIQ_VALUE", "Type": "Status"}
								]
							}
						],
						"Cast": "Self"
					},
					"Mount": {
						"Description ID": "Summon Mount",
						"Replace Value With Dice Result": [
							{
								"What To Replace": "UNIQ_VALUE",
								"Dice Name": "main_dice",
								"Description ID": "Replace Value With Dice Result for Summon Mount",
								"Calculations": [
									{"Operation": "Add", "Value": 6}
								],
								"Limit Minimum Value": 1,
								"Limit Maximum Value": 20
							}
						],
						"Buffs": [
							{
								"Name": "Summon",
								"Duration": 3,
								"Summon Name": "horse",
								"Servant": false,
								"Skills Enabled": false,
								"One Time Skills": false,
								"Can Use Phantasm": false,
								"Disappear After Summoner Death": true,
								"Mount": true,
								"Require Riding Skill": false,
								"Can Be Played": false,
								"Can Attack": false,
								"Can Evade": true,
								"Can Defence": true,
								"Can Parry": false,
								"Move Points": 2,
								"Attack Points": 0,
								"Phantasm Points Farm": false,
								"Limit": 3,
								"Servant Data Location": "Sub",
								"Starting Buffs": [
									{"Name": "Maximum HP Set", "Power": "UNIQ_VALUE", "Type": "Status"}
								]
							}
						],
						"Cast": "Self"
					},
					"Cell": {
						"Description ID": "Add Field Cell",
						"Buffs": [
							{"Name": "Create New Field Cell", "Min Connections": 2}
						],
						"Cast": "Self"
					},
					"Appearance Change": {
						"Description ID": "Appearance Change",
						"Buffs": [
							{"Name": "Appearance Change", "Duration": 5}
						],
						"Cast": "Self"
					}
				}
			}
		]
	},
	"Class Skill 2": {
		"Type": "Buff Granting",
		"Rank": "D",
		"Cooldown": NAN,
		"Description ID": "Class Skill 2",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Field Creation",
						"Amount": 3,
						"Config": {
							"Unique ID": "Hokusai_Territory",
							"Ignore Magical Defence": true,
							"Additional": null
						}
					}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 3": {
		"Rank": "B",
		"Type": "Buff Granting",
		"Cooldown": 10,
		"Description ID": "Class Skill 3",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 2, "Power": 3}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Thirty-Six Views of Mount Fuji": {
		"Rank": "B+",
		"Description ID": "Thirty-Six Views of Mount Fuji",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "All Enemies In Range",
				"Range": 4,
				"Damage": 6,
				"Effect Before Attack": [
					{
						"Buffs": [
							{"Name": "Def Down", "Duration": 3, "Power": 2}
						],
						"Cast": "Targets"
					}
				],
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Attribute", "Attribute": "Human", "Power": 4}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "All Enemies In Range",
				"Range": 4,
				"Damage": 12,
				"Effect Before Attack": [
					{
						"Buffs": [
							{"Name": "Def Down", "Duration": 3, "Power": 2}
						],
						"Cast": "Targets"
					}
				],
				"Phantasm Buffs": [
					{"Name": "ATK Up Against Attribute", "Attribute": "Human", "Power": 4}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Всё в природе: A+ - Накладывает на себя уклонение до конца следующего хода и заряжает шкалу фантазма на 2 очка. (Куллдаун - 5)",
		"Second Skill": "Связь отца и дочери: A - Увеличивает силу на 3 очка на 3 хода, даёт иммунитет к снятию баффов и иммунитет к дебаффам на 3 хода. (Куллдаун - 6)",
		"Third Skill": "Псевдоним: Внеземной осьминог: A - На 3 хода: каждая успешная атака понижает защиту цели на 2 на 3 хода; повышает шанс критических атак (1 и 6 на втором кубике). (Куллдаун - 7)",
		"Item Creation": "Создание Предметов (Картин): B - Материализует нарисованные объекты на выбор: Конь (6 + куб ОЗ), 4 Баррикады (5 + куб ОЗ), Новая клетка поля или Смена облика. (Куллдаун - 10)",
		"Summon Barriers": "Защитные баррикады: Призывает 4 столпа с ОЗ равным 5 + значение кубика.",
		"Replace Value With Dice Result for Summon Barriers": "Бросьте кубик (+5) для расчёта ОЗ призываемых баррикад.",
		"Summon Mount": "Маунт: Призывает коня с ОЗ равным 6 + значение кубика (+2 шага).",
		"Replace Value With Dice Result for Summon Mount": "Бросьте кубик (+6) для расчёта ОЗ призываемого маунта.",
		"Add Field Cell": "Клетка: Расширяет игровое поле новой клеткой минимум с 2 связями.",
		"Appearance Change": "Смена облика: Изменяет свой облик на 5 ходов.",
		"Class Skill 2": "Создание Территории: Захватывает клетку под собой и 3 клетки вокруг. На территории магический урон игнорирует магическую защиту. Активируется один раз.",
		"Class Skill 3": "Божественность: B - Увеличивает свою силу на 3 очка на два хода. (Куллдаун - 10)",
		"Thirty-Six Views of Mount Fuji": "Тридцать шесть видов горы Фудзи: Понижает защиту всех врагов в радиусе 4 клеток на 2 на 3 хода, затем наносит 6 урона (+4 по атрибуту Human).\nОверчардж: Понижает защиту на 2 на 3 хода и наносит 12 урона (+4 по атрибуту Human)."
	},
	"en": {
		"First Skill": "All in Nature: A+ - Grants Evade until the end of next turn and charges own NP gauge by 2. (Cooldown - 5)",
		"Second Skill": "Bond of Father and Daughter: A - Increases own ATK by 3, grants Buff Removal Resist and Debuff Immunity for 3 turns. (Cooldown - 6)",
		"Third Skill": "Alias: Extraterrestrial Octopus: A - For 3 turns: successful attacks inflict DEF Down (-2, 3 turns); grants Critical Hit Rate Up (1 and 6 on crit die). (Cooldown - 7)",
		"Item Creation": "Item Creation (Paintings): B - Materialize one option: Mount (6 + die HP), 4 Barricades (5 + die HP), New Field Cell, or Appearance Change. (Cooldown - 10)",
		"Summon Barriers": "Defensive Barricades: Summons 4 pillars with HP equal to 5 + dice result.",
		"Replace Value With Dice Result for Summon Barriers": "Roll dice (+5) to determine HP of the summoned barricades.",
		"Summon Mount": "Mount: Summons a horse with HP equal to 6 + dice result (+2 moves).",
		"Replace Value With Dice Result for Summon Mount": "Roll dice (+6) to determine HP of the summoned mount.",
		"Add Field Cell": "Cell: Expands the board by placing a new cell with at least 2 connections.",
		"Appearance Change": "Appearance Change: Changes appearance for 5 turns.",
		"Class Skill 2": "Territory Creation: Captures own cell and 3 adjacent cells where Magical damage ignores Magic Resistance. Can only be activated once.",
		"Class Skill 3": "Divinity: B - Increases own ATK by 3 for two turns. (Cooldown - 10)",
		"Thirty-Six Views of Mount Fuji": "Thirty-Six Views of Mount Fuji: Lowers DEF of all enemies within 4 cells by 2 for 3 turns, then deals 6 damage (+4 vs Human attribute).\nOvercharge: Lowers DEF by 2 for 3 turns, then deals 12 damage (+4 vs Human attribute)."
	}
}