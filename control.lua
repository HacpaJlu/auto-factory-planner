local Projects=require('scripts.projects')
local Catalogue=require('scripts.catalogue')
local Chain=require('scripts.chain_ui')
local Model=require('scripts.model')
local Layout=require('scripts.layout')
local Paving=require('scripts.paving')
local EnergyCityblock=require('scripts.energy_cityblock')
local RocketCityblock=require('scripts.rocket_cityblock')
local U=require('scripts.util')
local function init() storage.afp=storage.afp or {};Projects.init() end
local UI=require("scripts.gui")
script.on_init(init)
script.on_configuration_changed(function(event)
  init()
  local updated=event.mod_changes[script.mod_name]
  for _,s in pairs(storage.afp)do
    if s.snap_grid then s.roboports=true end
    if updated then s.plan=nil;s.ui_model=nil;s.ui_model_error=nil end
  end
  for _,player in pairs(game.players) do if player.gui.screen.afp then UI.open(player) end end
end)
script.on_event(defines.events.on_tick,function(e) Projects.tick(e);UI.tick(e) end)
script.on_event({defines.events.on_built_entity,defines.events.on_robot_built_entity,defines.events.script_raised_built,defines.events.script_raised_revive},Projects.built)
script.on_event({defines.events.on_player_mined_entity,defines.events.on_robot_mined_entity,defines.events.on_entity_died,defines.events.script_raised_destroy},Projects.removed)
script.on_event({defines.events.on_player_built_tile,defines.events.on_robot_built_tile,defines.events.on_player_mined_tile,
  defines.events.on_robot_mined_tile,defines.events.script_raised_set_tiles},Paving.changed)
script.on_event(defines.events.on_gui_opened,function(e)
  if e.entity and e.entity.valid and e.entity.name=='afp-controller' then
    local player=game.get_player(e.player_index)
    if player.force==e.entity.force then UI.open_project(player,Projects.get(e.entity)) else player.print({'afp-error.project-force'}) end
  end
end)
script.on_event("afp-open",function(e) UI.open(game.get_player(e.player_index)) end)
script.on_event(defines.events.on_lua_shortcut,function(e) if e.prototype_name=="afp-open" then UI.open(game.get_player(e.player_index)) end end)
script.on_event(defines.events.on_gui_click,UI.click)
script.on_event(defines.events.on_player_selected_area,UI.port_selected)
script.on_event(defines.events.on_player_alt_selected_area,UI.port_selected)
script.on_event('afp-port-rotate',UI.port_rotate)
script.on_event(defines.events.on_player_cursor_stack_changed,UI.port_cursor_changed)
script.on_event({defines.events.on_research_finished,defines.events.on_research_reversed},UI.research_changed)
script.on_event({defines.events.on_gui_selection_state_changed,defines.events.on_gui_elem_changed,defines.events.on_gui_text_changed,defines.events.on_gui_checked_state_changed},UI.changed)
script.on_event(defines.events.on_gui_selected_tab_changed,UI.tab_changed)
script.on_event(defines.events.on_string_translated,UI.translated)
script.on_event(defines.events.on_player_locale_changed,UI.locale_changed)
script.on_event(defines.events.on_gui_closed,function(e)
  if e.element and e.element.valid and e.element.name=="afp" then e.element.destroy() end
end)
script.on_event(defines.events.on_entity_settings_pasted,UI.paste_settings)
script.on_event(defines.events.on_player_removed,function(e) UI.remove(e.player_index) end)
commands.add_command("afp",{"afp.command"},function(e) if e.player_index then UI.open(game.get_player(e.player_index)) end end)
local function project_snapshot(id)
  local project=storage.afp_projects and storage.afp_projects[id]
  if not project then return nil end
  return {id=id,anchor=project.anchor,revision=project.revision,members=project.members,specs=project.specs,retiring=project.retiring,
    status=project.status,error=project.error,pending=project.pending,area=project.area,buffers=project.buffers,config=project.config,
    paving_tiles=project.paving_tiles,pending_tiles=project.pending_tiles,inputs=project.inputs,changes=project.changes,offset=project.offset,
    layout_revision=project.layout_revision,recipe_bus_order=project.recipe_bus_order,intake_revision=project.intake_revision,
    copied_settings=project.copied_settings,settings_revision=project.settings_revision,demolishing=project.demolishing}
end
local function project_plan(id,settings)
  local project=storage.afp_projects[id]
  if not project or not project.anchor.valid then error({'afp-error.project-missing'},0) end
  local catalogue=Catalogue.build(project.anchor.force)
  local input=U.copy(settings);input._project=Projects.context(id)
  if input.mode=='energy' then return EnergyCityblock.plan(catalogue,input) end
  if input.mode=='rocket' then return RocketCityblock.plan(catalogue,input) end
  local plan=Model.calculate(catalogue,input)
  return Layout.generate(catalogue,input,plan)
end
local function prepare_project(id,options,mode)
  local project=storage.afp_projects[id]
  if not project or not project.anchor.valid then error('Factory controller is missing.',0) end
  local mall=mode=='mall'
  if not mall and (type(options.rate)~='number' or not(options.rate>0 and options.rate<=1000000)) then
    error('Invalid production rate.',0)
  end
  local catalogue=Catalogue.build(project.anchor.force)
  local settings={mode=mode,rate=mall and 0 or options.rate,targets={},
    decisions={},snap_grid=true,roboports=true,max_width=50,layout_search=true,paving='stone-brick',
    growth_direction=options.direction or 1,manual_loading=not mall and options.manual_loading==true or nil}
  if mall then settings.infrastructure={chest='iron-chest'} end
  local function choose(process)
    if type(process)~='table' or (process.item~=nil)==(process.fluid~=nil) then
      error('Specify one item or fluid for the production target.',0)
    end
    local name=process.item or process.fluid
    if type(name)~='string' or name=='' then error('Invalid production target.',0) end
    local key=U.key(process.item and 'item' or 'fluid',name)
    if settings.decisions[key]then error('Duplicate production target: '..name,0)end
    local recipes=Catalogue.recipes(catalogue,key,false)
    local recipe=process.recipe or (#recipes==1 and recipes[1])
    if not recipe then error('Specify an unlocked recipe for '..name,0)end
    local decision=Chain.choice(catalogue,key,recipe,process.machine,process.fuel)
    if not decision or process.machine and decision.machine~=process.machine then
      error('Recipe or machine unavailable for '..name,0)
    end
    if process.fuel and decision.fuel~=process.fuel then
      error('Fuel unavailable for '..name..': '..process.fuel,0)
    end
    settings.decisions[key]=decision
    return key
  end
  if mall then
    if type(options.targets)~='table' or #options.targets<1 or #options.targets>50 then error('Invalid mall targets.',0) end
    for _,process in ipairs(options.targets) do
      if type(process.stacks)~='number' or process.stacks%1~=0 or process.stacks<1 then error('Invalid mall stack count.',0) end
      settings.targets[#settings.targets+1]={key=choose(process),stacks=process.stacks}
    end
  else
    settings.targets[1]={key=choose(options.product),rate=options.rate}
  end
  settings.target=settings.targets[1].key
  for _,process in ipairs(options.internal or {})do choose(process)end
  local _,_,seen=Chain.resources(catalogue,settings)
  for key in pairs(settings.decisions)do
    if not seen[key]then error('Internal product is not used by the factory: '..key,0)end
  end
  Chain.prepare(catalogue,settings)
  return settings
end
remote.add_interface('auto_factory_planner',{
  register_controller=function(anchor)return Projects.get(anchor).id end,
  get_project=project_snapshot,
  prepare_rate_project=function(id,options) return prepare_project(id,options,'rate') end,
  prepare_mall_project=function(id,options) return prepare_project(id,options,'mall') end,
  prepare_energy_project=function(id,options)
    local project=storage.afp_projects[id]
    if not project or not project.anchor.valid then error('Factory controller is missing.',0) end
    return EnergyCityblock.prepare(options)
  end,
  prepare_rocket_project=function(id)
    local project=storage.afp_projects[id]
    if not project or not project.anchor.valid then error('Factory controller is missing.',0) end
    return RocketCityblock.prepare()
  end,
  plan_project=project_plan,
  check_city_ground=Projects.check_city_ground,
  check_project_placement=Projects.check_placement,
  preview_project=function(id,settings) return Projects.preview(id,settings,project_plan(id,settings)) end,
  update_requirements=function(id,settings) return Projects.update_requirements(id,settings,project_plan(id,settings)) end,
  apply_project=function(id,settings,revision)
    Projects.apply(id,settings,project_plan(id,settings),nil,revision)
    return project_snapshot(id)
  end,
  demolish_project=function(id,revision)Projects.demolish(id,nil,revision);return project_snapshot(id)end
})
if script.active_mods['afp-project-tests'] then require('__afp-project-tests__/bridge').setup(UI) end

if script.active_mods['afp-integration']then require('__afp-integration__/bridge').setup()end
