extends Node

var default_stats = {
	"hp": 28,
	"servant_class": "Lancer",
	"ideology": ["Chaotic", "Evil"],
	"gender": "Female",
	"attribute": "Earth",
	"attack_range": 2,
	"attack_power": 5,
	"strength": "A",
	"agility": "D",
	"endurance": "B",
	"luck": "B",
	"magic": {"Rank": "B", "Power": 0, "Resistance": 4},
	"traits": [
		"Costume-Owning",
		"Divinity",
		"Female",
		"Hominidae Servant",
		"Humanoid",
		"Immune to Pigify",
		"King",
		"Pseudo-Servant",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish"
	]
}

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 6,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Debuff Immune", "Duration": 1.5},
					{"Name": "Instant-Kill Immunity", "Duration": 1.5},
					{"Name": "Invincible", "Duration": 1.5}
				],
				"Cast": "Self"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 6,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 3},
					{"Name": "ATK Up", "Power": 3, "Duration": 1},
					{"Name": "Reduce Skills Cooldown", "Power": 1}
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
					{"Name": "Blessing of Kur", "Duration": 3},
					{"Name": "Def Up X", "Duration": 3, "Power": 2},
					{"Name": "NP Gain Up", "Duration": 3, "Power": 1},
					{"Name": "Max HP Plus", "Duration": 3, "Power": 10}
				],
				"Cast": "All Allies"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "B",
		"Cooldown": 9,
		"Description ID": "Class Skill 1",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Power": 3, "Duration": 3}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 2": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": NAN,
		"Description ID": "Class Skill 2",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Field Creation",
						"Amount": 5,
						"Config": {
							"Np Up Every N Turn": 2,
							"Ignore Magical Defence": false,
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
	"Kur Ki Gal Irkalla": {
		"Rank": "A",
		"Description ID": "Kur Ki Gal Irkalla",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "All Enemies In Range",
				"Range": 3,
				"Damage": 7,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "ATK Up", "Duration": 3, "Power": 3},
							{"Name": "Debuff Immune", "Duration": 3},
							{"Name": "Instant-Kill Immunity", "Duration": 3}
						],
						"Cast": "All Allies",
						"Cast Condition": {
							"Condition": "All",
							"Buff": ["Blessing of Kur"]
						}
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "All Enemies In Range",
				"Range": 3,
				"Damage": 14,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "ATK Up", "Duration": 5, "Power": 5},
							{"Name": "Debuff Immune", "Duration": 5},
							{"Name": "Instant-Kill Immunity", "Duration": 5}
						],
						"Cast": "All Allies",
						"Cast Condition": {
							"Condition": "All",
							"Buff": ["Blessing of Kur"]
						}
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Скрытая Корона Величия: A - Даёт себе иммунитет ко всем дебаффам до конца следующего хода, иммунитет к Мгновенной Смерти до конца следующего хода и неуязвимость до конца следующего хода. (Куллдаун - 6)",
		"Second Skill": "Всплеск Маны: A+ - Увеличивает свою силу на 3 очка на один ход, увеличивает Шкалу Фантазма на 3 очка и снижает куллдауны навыков на 1. (Куллдаун - 6)",
		"Third Skill": "Защита Подземного Мира: EX - Дарует себе и союзникам Благословение Кур на три хода, а также: удваивает защиту, увеличивает прирост Фантазма (+2 вместо +1 за успешную атаку), увеличивает макс. ОЗ на 10. (Куллдаун - 8)",
		"Class Skill 1": "Ядро Богини: Повышает свою силу на 3 очка на три хода. (Куллдаун - 9)",
		"Class Skill 2": "Создание Территории: Захватывает одну клетку и пять клеток вокруг неё. Стоя на этих клетках, Лансер поднимает свою шкалу фантазма на 1 раз в два хода. Активируется лишь один раз.",
		"Kur Ki Gal Irkalla": "Kur Ki Gal Irkalla - Наносит 7 урона всем врагам в радиусе 3 клеток, затем дарует всем союзникам с Благословением Кур на 3 хода: Иммунитет к дебаффам, Иммунитет к Мгновенной Смерти, +3 Силы.\nОверчардж: Наносит 14 урона всем врагам в радиусе 3 клеток, затем дарует союзникам с Благословением Кур те же баффы на 5 ходов (+5 Силы)."
	},
	"en": {
		"First Skill": "Hidden Great Crown: A - Grants self Debuff Immunity, Instant-Kill Immunity, and Invincible until the end of next turn. (Cooldown - 6)",
		"Second Skill": "Mana Burst (Cage): A+ - Increases own Attack by 3 for 1 turn, charges NP gauge by 3, and reduces own skill cooldowns by 1. (Cooldown - 6)",
		"Third Skill": "Blessing of Kur: EX - Grants self and allies Blessing of Kur for 3 turns, plus: doubles defense, increases NP gain (+2 instead of +1 per successful attack), and increases Max HP by 10. (Cooldown - 8)",
		"Class Skill 1": "Core of the Goddess: Increases own Attack by 3 for three turns. (Cooldown - 9)",
		"Class Skill 2": "Territory Creation: Captures one cell and five cells around it. Standing on these cells, Lancer gains +1 NP every 2 turns. Can only be activated once.",
		"Kur Ki Gal Irkalla": "Kur Ki Gal Irkalla - Deals 7 damage to all enemies within a 3-cell radius, then grants all allies with Blessing of Kur for 3 turns: Debuff Immunity, Instant-Kill Immunity, +3 ATK.\nOvercharge: Deals 14 damage and grants the buffs for 5 turns (+5 ATK)."
	}
}