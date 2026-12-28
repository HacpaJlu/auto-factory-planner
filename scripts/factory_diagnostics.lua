-- Summarise the live state of this project's production machines.  A status
-- is a snapshot, not a measured production rate or a diagnosis of a belt.
local D={}
local machine_types={['assembling-machine']=true,furnace=true}

function D.collect(project)
  local result={working=0,ingredients=0,power=0,fuel=0,output=0,other=0,missing=0,total=0}
  local codes=defines.entity_status
  local category={}
  local function add(name,group) if codes[name] then category[codes[name]]=group end end
  for _,name in ipairs({'no_ingredients','item_ingredient_shortage','fluid_ingredient_shortage'}) do add(name,'ingredients') end
  for _,name in ipairs({'no_power','low_power'}) do add(name,'power') end
  add('no_fuel','fuel')
  for _,name in ipairs({'full_output','waiting_for_space_in_destination'}) do add(name,'output') end
  add('working','working')
  for _,spec in ipairs(project.specs or {}) do
    local prototype=prototypes.entity[spec.name]
    if prototype and machine_types[prototype.type] then
      result.total=result.total+1
      local entity=(project.members or {})[spec.entity_number]
      if not entity or not entity.valid or entity.type=='entity-ghost' then
        result.missing=result.missing+1
      else
        local group=category[entity.status] or 'other'
        result[group]=result[group]+1
      end
    end
  end
  return result
end

return D
