extends Node

var default_stats = {
	"hp": 15,
	"servant_class": "Caster",
	"ideology": ["Neutral", "Evil"],
	"attribute": "Sky",
	"gender": "Female",
	"attack_range": 1,
	"attack_power": 1,
	"strength": "E",
	"agility": "B",
	"endurance": "E",
	"luck": "D",
	"can_magic_attack": true,
	"magic": {"Rank": "A", "Power": 10, "Resistance": 5},
	"traits": [
		"Animal Characteristics Servant",
		"Demonic Beast Servant",
		"Divine Spirit",
		"Divinity",
		"Goddess Servant",
		"Humanoid",
		"Non-Hominidae Servant",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish"
	]
}

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 5,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Discharge", "Power": 1}
				],
				"Cast": "Single Enemie In Range",
				"Cast Range": 99
			},
			{
				"Buffs": [
					{"Name": "NP Strength Up X", "Power": 2, "Duration": 3}
				],
				"Cast": "All Allies"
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
					{"Name": "Def Up X", "Power": 2, "Duration": 0.5},
					{"Name": "Def Up X", "Power": 2, "Duration": 3}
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
					{"Name": "ATK Up", "Duration": 3, "Power": 4},
					{
						"Name": "ATK Up",
						"Condition": {
							"Who To Check": "Self",
							"What To Check": "Magic Power",
							"Bigger Than": 0
						},
						"Duration": 3,
						"Power": 4
					},
					{"Name": "Heal", "Power": 9},
					{
						"Name": "Absorb Buffs",
						"Duration": 3,
						"Buffs Names": ["Heal", "Debuff Removal"]
					}
				],
				"Cast": "Single Allie"
			}
		]
	},
	"Class Skill 1": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": NAN,
		"Description ID": "Class Skill 1",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Field Creation",
						"Amount": 5,
						"Config": {
							"Np Up Every N Turn": 1,
							"Ignore Magical Defence": true,
							"Additional": null
						}
					}
				],
				"Cast": "Self"
			}
		]
	},
	"Class Skill 2": {
		"Type": "Buff Granting",
		"Rank": "B",
		"Cooldown": 8,
		"Description ID": "Class Skill 2",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Power": 4, "Duration": 3}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Suiten Nikkō Amaterasu Yano Shizu-Ishi": {
		"Rank": "B",
		"Description ID": "Suiten Nikkō Amaterasu Yano Shizu-Ishi",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Buff Granting",
				"Range": 0,
				"Damage": 0,
				"Effect": [
					{
						"Buffs": [
							{"Name": "Reduce Skills Cooldown", "Power": 1},
							{"Name": "Heal", "Power": 13},
							{"Name": "NP Charge", "Power": 3}
						],
						"Cast": "All Allies"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "Buff Granting",
				"Range": 0,
				"Damage": 0,
				"Effect": [
					{
						"Buffs": [
							{"Name": "Reduce Skills Cooldown", "Power": 2},
							{"Name": "Heal", "Power": 22},
							{"Name": "NP Charge", "Power": 6}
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
		"First Skill": "Мантра: Безграничный Солнечный Свет: A - Понижает Шкалу Фантазма одного противника на 1 и удваивает силу фантазма союзников на 3 хода. (Куллдаун - 5)",
		"Second Skill": "Перевоплощение: A - Удваивает защиту до конца хода и дополнительно удваивает защиту на 3 хода. (Куллдаун - 6)",
		"Third Skill": "Лисичья Свадьба: EX - Увеличивает себе или союзнику силу на 4 (при наличии маг. атаки — на 8) на 3 хода, лечит 9 ОЗ и перенаправляет вражеские навыки лечения/снятия дебаффов на эту цель. (Куллдаун - 7)",
		"Class Skill 1": "Создание Территории: Захватывает клетку под собой и 5 клеток вокруг. Магический урон на территории игнорирует маг. защиту, а Кастер получает +1 НФ раз в ход. Активируется один раз.",
		"Class Skill 2": "Божественность: Увеличивает свою силу на 4 очка на 3 хода. (Куллдаун - 8)",
		"Suiten Nikkō Amaterasu Yano Shizu-Ishi": "Suiten Nikkō Amaterasu Yano Shizu-Ishi: Всей команде снижает куллдауны навыков на 1, лечит 13 ОЗ и заряжает Фантазм на 3.\nОверчардж: Снижает куллдауны на 2, лечит 22 ОЗ и заряжает Фантазм на 6."
	},
	"en": {
		"First Skill": "Witchcraft: A - Drains 1 NP from one enemy and doubles allies' NP damage for 3 turns. (Cooldown - 5)",
		"Second Skill": "Morph: A - Doubles own DEF until end of turn, and stacks another double DEF for 3 turns. (Cooldown - 6)",
		"Third Skill": "Fox's Wedding: EX - Grants self or one ally +4 ATK (+8 if they have Magic attack) for 3 turns, heals 9 HP, and redirects enemy Heal / Debuff Removal skills to this target. (Cooldown - 7)",
		"Class Skill 1": "Territory Creation: Captures own cell and 5 adjacent cells where Magic damage ignores Magic Resistance and Caster gains +1 NP per turn. Can only be activated once.",
		"Class Skill 2": "Divinity: Increases own ATK by 4 for 3 turns. (Cooldown - 8)",
		"Suiten Nikkō Amaterasu Yano Shizu-Ishi": "Suiten Nikkō Amaterasu Yano Shizu-Ishi: For all allies, reduces skill cooldowns by 1, heals 13 HP, and charges NP by 3.\nOvercharge: Reduces skill cooldowns by 2, heals 22 HP, and charges NP by 6."
	}
}