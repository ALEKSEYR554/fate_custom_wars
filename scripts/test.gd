@tool
extends EditorScript

func _run() -> void:
	var num_teams = 2
	var max_per_team = 1
	var teams = ["1","2","3","4","5"]
	print(split_into_teams(teams,num_teams,max_per_team))
	

func split_into_teams(pu_ids: Array, num_teams: int, max_per_team: int) -> Dictionary:
	var teams: Dictionary = {}
	var current_index: int = 0
	var total_ids: int = pu_ids.size()
	
	print("max_per_team = ",max_per_team)
	#  2          1              5
	if num_teams*max_per_team < pu_ids.size():
		max_per_team = ceil((pu_ids.size()*1.0/num_teams))
	print("max_per_team2 = ",max_per_team)
	for i in range(1, num_teams + 1):
		var team_name = "team_" + str(i)
		var team_members: Array =[]
		
		# Заполняем команду до M участников
		for j in range(max_per_team):
			if current_index < total_ids:
				team_members.append(pu_ids[current_index])
				current_index += 1
			else:
				break # Если игроки закончились, прерываем цикл
				
		# Добавляем команду в словарь (даже если она пустая, либо можно добавить условие if team_members.size() > 0:)
		if team_members.size() > 0:
			teams[team_name] = team_members
		
		# Если все игроки распределены, можно выйти из цикла раньше
		if current_index >= total_ids:
			break
			
	return teams
