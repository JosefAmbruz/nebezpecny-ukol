class_name SkillRegistry
extends Resource

@export var skills: Array[SkillData] = []


func get_skill(skill_id: StringName) -> SkillData:
	for skill in skills:
		if skill and skill.id == skill_id:
			return skill
	return null


func get_all_skills() -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill in skills:
		if skill:
			result.append(skill)
	return result
