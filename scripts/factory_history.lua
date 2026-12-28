local History={}
local path='auto-factory-planner/factories.jsonl'

local function record(kind,surface,force,details)
  details.kind=kind
  details.schema=1
  details.tick=game.tick
  local settings=surface.map_gen_settings
  details.seed=settings and settings.seed
  details.surface=surface.name
  details.force=force.name
  details.mod_version=script.active_mods[script.mod_name]
  local ok,err=pcall(function() helpers.write_file(path,helpers.table_to_json(details)..'\n',true) end)
  if not ok then log('AFP factory history: '..tostring(err)) end
  return ok
end

function History.project(project,tiles)
  if project.history_revision==project.revision then return end
  local anchor=project.anchor
  if record('factory',anchor.surface,anchor.force,{
    project=project.id,revision=project.revision,controller=anchor.position,status=project.status,
    settings=project.config,entities=project.specs,tiles=tiles,inputs=project.inputs,area=project.area,city_bounds=project.city_bounds,
    changes=project.changes
  }) then project.history_revision=project.revision end
end

function History.existing(project)
  if not project.specs or project.revision==0 or project.pending or project.demolishing
    or project.status=='demolished' or project.history_revision==project.revision then return end
  local tiles={}
  for _,tile in pairs(project.paving_tiles or {}) do
    tiles[#tiles+1]={name=tile.name,position=tile.position}
  end
  History.project(project,tiles)
end

function History.blueprint(player,settings,plan,stack)
  record('blueprint',player.surface,player.force,{
    settings=settings,entities=plan.entities,tiles=plan.tiles,ports=plan.ports,counts=plan.counts,
    bounds=plan.local_bounds,block=plan.primary_city_block,blueprint=stack.export_stack()
  })
end

return History
