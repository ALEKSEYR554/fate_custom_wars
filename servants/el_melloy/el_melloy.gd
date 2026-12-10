extends Node

var default_stats = {
	"hp": 15,
	"servant_class": "Caster",
	"ideology": ["Neutral", "Good"],
	"gender": "Male",
	"attack_range": 1,
	"attack_power": 1,
	"strength": "E",
	"attribute": "Human",
	"agility": "D",
	"endurance": "E",
	"luck": "B+",
	"can_magic_attack": true,
	"magic": {"Rank": "A+", "Power": 12, "Resistance": 6},
	"traits": [
		"Hominidae Servant",
		"Humanoid",
		"Living Human",
		"Loved One",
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
		"Cooldown": 7,
		"Description ID": "First Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "Critical Strength Up X", "Duration": 3, "Power": 2},
					{"Name": "NP Charge", "Power": 2}
				],
				"Cast": "Single Allie"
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
					{"Name": "Def Up X", "Duration": 3, "Power": 2},
					{"Name": "Damage Cut", "Duration": 3, "Power": 2},
					{"Name": "NP Charge", "Power": 1}
				],
				"Cast": "All Allies"
			}
		]
	},
	"Third Skill": {
		"Type": "Buff Granting",
		"Rank": "A+",
		"Cooldown": 7,
		"Description ID": "Third Skill",
		"Effect": [
			{
				"Buffs": [
					{"Name": "ATK Up", "Duration": 3, "Power": 3},
					{"Name": "NP Charge", "Power": 1}
				],
				"Cast": "All Allies"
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
		"Type": "Potion Creating",
		"Rank": "B",
		"Cooldown": 8,
		"Description ID": "Class Skill 2",
		"Effect": [
			{
				"Buffs": [
					{
						"Name": "Potion creation",
						"Max Limit": 2,
						"Potions": {
							"Heal Potion": {
								"Description ID": "Heal Potion",
								"Cast": "Single Allie In Range",
								"Range": 2,
								"Buff": [
									{"Name": "Heal", "Power": 5},
									{"Name": "Debuff Removal"}
								]
							},
							"Poison Potion": {
								"Description ID": "Poison Potion",
								"Cast": "Single Enemie In Range",
								"Range": 2,
								"Buff": [
									{
										"Name": "Poison",
										"Duration": 3,
										"Power": 1,
										"Trigger": "End Turn",
										"Effect On Trigger": "Take Damage By Power"
									}
								]
							}
						}
					}
				],
				"Cast": "Self"
			}
		]
	}
}

var phantasms = {
	"Unreturning Formation": {
		"Rank": "A",
		"Description ID": "Unreturning Formation",
		"Overcharges": {
			"Default": {
				"Cost": 6,
				"Attack Type": "Buff Granting",
				"Range": 0,
				"Damage": 0,
				"Effect": [
					{
						"Buffs": [
							{"Name": "NP Discharge", "Power": 1},
							{"Name": "Def Down X", "Duration": 3, "Power": 2}
						],
						"Cast": "All Enemies"
					},
					{
						"Buffs": [
							{
								"Name": "Roll dice for effect",
								"Buff To Add": [
									{"Name": "Paralysis", "Duration": 1},
									{"Name": "Curse", "Duration": 5, "Power": 1, "Trigger": "End Turn"}
								]
							}
						],
						"Cast": "All Enemies"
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
							{"Name": "NP Discharge", "Power": 2},
							{"Name": "Def Down X", "Duration": 3, "Power": 2}
						],
						"Cast": "All Enemies"
					},
					{
						"Buffs": [
							{
								"Name": "Roll dice for effect",
								"Buff To Add": [
									{"Name": "Paralysis", "Duration": 1},
									{"Name": "Curse", "Duration": 5, "Power": 2, "Trigger": "End Turn"}
								]
							}
						],
						"Cast": "All Enemies"
					}
				]
			}
		}
	}
}

var translation = {
	"ru": {
		"First Skill": "Проницательный Взгляд: А - Увеличивает вдвое наносимый критический урон себе или одному союзнику на три хода, а также восполняет Шкалу Фантазма на 2 очка. (Куллдаун - 7)",
		"Second Skill": "Совет Стратега: А+ - Увеличивает себе и союзникам защиту вдвое на три хода, а также понижает сверху получаемый урон на 2 очка пока действует этот навык + восполняет Шкалу Фантазма на 1 очко себе и союзникам. (Куллдаун - 7)",
		"Third Skill": "Командование Стратега: А+ - Увеличивает себе и союзникам силу на 3 очка на три хода, а также восполняет Шкалу Фантазма на 1 очко. (Куллдаун - 7)",
		"Class Skill 1": "Создание Территории: Захватывает одну клетку и пять клеток вокруг неё. Все захваченные клетки становятся территорией на которой Магический урон никогда не понижается. Стоя на этих клетках Кастер поднимает свою шкалу фантазма на одну единицу раз в ход. Этот навык можно активировать лишь один раз.",
		"Class Skill 2": "Создание Предметов: Кастер может создавать различные яды или зелья для восстановления здоровья. (Макс. количество: 2 штуки) (За ход можно сделать только одно зелье/яд) (Куллдаун - 8)",
		"Unreturning Formation": "Unreturning Formation: Понижает всем противникам Шкалу Фантазма на одно очко, понижает им защиту вдвое на три хода, после чего бросает кубик вместе с другими игроками: Если у противников выпавший результат ниже чем у Вэйвера, то они парализуются на один ход и получают дебафф Проклятья (Наносит 1 урона в конце хода) на пять ходов.\nОверчардж: Понижает всем противникам Шкалу Фантазма на два очка, понижает им защиту вдвое на три хода, после чего бросает кубик: при проигрыше паралич на один ход и Проклятье (2 урона в конце хода) на пять ходов.",
		"Heal Potion": "Зелье лечения: Восполняет 5 очков здоровья, а также снимает все дебаффы себе или другому слуге в радиусе двух клеток.",
		"Poison Potion": "Яд: Накладывает на одного слугу в радиусе двух клеток состояние отравления и понижает здоровье на 1 очко каждый ход на протяжении трёх ходов."
	},
	"en": {
		"First Skill": "Discerning Eye: A - Doubles critical damage dealt to self or one ally for three turns, and restores NP gauge by 2 points. (Cooldown - 7)",
		"Second Skill": "Strategist's Advice: A+ - Doubles defense of self and allies for three turns, reduces final incoming damage by 2 points (Damage Cut) while active, and restores NP gauge by 1 point to self and allies. (Cooldown - 7)",
		"Third Skill": "Strategist's Command: A+ - Increases attack of self and allies by 3 points for three turns, and restores NP gauge by 1 point. (Cooldown - 7)",
		"Class Skill 1": "Territory Creation: Captures one cell and five cells around it. All captured cells become a territory where Magic damage ignores Magic Resistance. Standing on these cells, Caster raises their NP gauge by 1 once per turn. Can only be activated once.",
		"Class Skill 2": "Item Creation: Caster can create poisons or healing potions. (Max: 2 pieces, 1 per turn) (Cooldown - 8)",
		"Unreturning Formation": "Unreturning Formation: Reduces NP gauge of all opponents by 1, halves their defense for 3 turns, then rolls dice against them: if lower than Waver, they are Paralyzed for 1 turn and afflicted with Curse (1 damage at end of turn) for 5 turns.\nOvercharge: Reduces NP gauge by 2, halves defense for 3 turns, Curse deals 2 damage per turn.",
		"Heal Potion": "Heal Potion: Restores 5 HP and removes all debuffs from self or an ally within 2 cells.",
		"Poison Potion": "Poison Potion: Inflicts Poison (1 damage at end of turn for 3 turns) on one enemy within 2 cells."
	}
}