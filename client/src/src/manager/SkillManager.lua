SkillManager = {}
SkillManager.skills = {}

function SkillManager:addSkill(data)
	local skillid = data.skillid;
    local conf = skillConf[skillid];
    local skillClass = "return "..conf.sz_class..":new()";
    local createSkillFunc = loadstring(skillClass);
    local skill = createSkillFunc();

	skill:setBaseData(data);
    skill:initAttribute(conf);
    self:registSkill(skill);

    return skill;
end

function SkillManager:registSkill(skill)
    table.insert(self.skills, #self.skills+1, skill);
end

function SkillManager:release()
	for k,v in pairs(SkillManager.skills) do
		v:release();
	end

	SkillManager.skills = {}
end
