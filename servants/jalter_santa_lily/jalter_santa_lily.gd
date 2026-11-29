extends Node

var default_stats = {
	"hp": 24,
	"servant_class": "Lancer",
	"ideology": ["Chaotic", "Good"],
	"gender": "Female",
	"attribute": "Human",
	"attack_range": 2,
	"attack_power": 3,
	"strength": "C",
	"agility": "A",
	"endurance": "D",
	"luck": "A++",
	"magic": {"Rank": "B", "Power": 0, "Resistance": 4},
	"traits": [
		"Artoria Face",
		"Child Servant",
		"Hominidae Servant",
		"Humanoid",
		"Servant",
		"Seven Knights Servant",
		"Weak to Enuma Elish"
	]
}

var skills = {
	"First Skill": {
		"Type": "Buff Granting",
		"Rank": "C",
		"Cooldown": 5,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Heal", "Power": 13},
					{"Name": "Buff Removal", "Types To Remove": ["Crit Block"]}
				],
				"Cast": "Single Allie"
			}
		]
	},
	"Second Skill": {
		"Type": "Buff Granting",
		"Rank": "A",
		"Cooldown": 5,
		"Description ID": "Second Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "NP Charge", "Power": 1},
					{"Name": "Debuff Immune", "Duration": 3}
				],
				"Cast": "Self"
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
					{"Name": "Invincible", "Duration": 1.5},
					{"Name": "ATK Up", "Duration": 1, "Power": 3},
					{"Name": "HP Drain", "Power": 2}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"La Grâce Fille Noël": {
		"Rank": "A+",
		"Description ID": "La Grâce Fille Noël",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "All Enemies In Range",
				"Range": 3,
				"Damage": 6,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "ATK Up", "Duration": 3, "Power": 3},
							{"Name": "HP Recovery Up X", "Duration": 3, "Power": 2}
						],
						"Cast": "All Allies"
					}
				]
			},
			"Overcharge": {
				"Cost": 12,
				"Attack Type": "All Enemies In Range",
				"Range": 3,
				"Damage": 12,
				"effect_after_attack": [
					{
						"Buffs": [
							{"Name": "ATK Up", "Duration": 3, "Power": 5},
							{"Name": "HP Recovery Up X", "Duration": 3, "Power": 2}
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
		"First Skill": "Святой Подарок: C - Восполняет себе или союзнику здоровье на 13 очков, а также снимает дебафф отключения критов. (Куллдаун - 5)",
		"Second Skill": "Переворот в Себе: A - Заряжает свою Шкалу Фантазма на 1 очко и даёт себе иммунитет к дебаффам на три хода. (Куллдаун - 5)",
		"Third Skill": "Эфемерная Мечта: EX - Даёт себе Неуязвимость до конца следующего хода и +3 к силе на один ход, но после активации теряет 2 ОЗ (навык не может убить). (Куллдаун - 6)",
		"La Grâce Fille Noël": "La Grâce Fille Noël: Наносит 6 урона всем врагам в радиусе 3 клеток, затем увеличивает себе и союзникам силу на 3 и удваивает восполнение здоровья на 3 хода.\nОверчардж: Наносит 12 урона, увеличивает силу на 5 и удваивает восполнение здоровья на 3 хода."
	},
	"en": {
		"First Skill": "Saint's Gift: C - Restores 13 HP to self or one ally and removes Crit Block debuff. (Cooldown - 5)",
		"Second Skill": "Self-Transformation: A - Charges own NP gauge by 1 and grants Debuff Immunity for three turns. (Cooldown - 5)",
		"Third Skill": "Ephemeral Dream: EX - Grants Invincible until the end of next turn and +3 ATK for 1 turn, then loses 2 HP (cannot kill). (Cooldown - 6)",
		"La Grâce Fille Noël": "La Grâce Fille Noël: Deals 6 damage to all enemies within 3 cells, then grants self and allies +3 ATK and doubles HP recovery for 3 turns.\nOvercharge: Deals 12 damage, grants +5 ATK and doubles HP recovery for 3 turns."
	}
}