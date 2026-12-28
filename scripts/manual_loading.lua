local U=require('scripts.util')
local A=require('scripts.arrangement')
local G=require('scripts.geometry')
local Frame=require('scripts.production_frame')
local Paving=require('scripts.paving')
local Progress=require('scripts.progress')
local M={}

function M.begin(c,s,plan)
  local g=G.new()
  local turns,mirror=A.orientation(s)
  plan.orientation={turns=turns,mirror=mirror}
  plan.width_axis=Paving.axis(s)
  Frame.prepare(s,plan,turns,mirror)
  local context=s._project
  local old=context and context.manual_machines
  if old and context.offset and context.orientation and context.orientation.turns==turns
    and context.orientation.mirror==mirror then plan.project_offset=U.copy(context.offset)
  else old=nil end
  local x,y,width=0,0,Paving.limit(s)or 44
  if plan.production_anchor then
    local left,top,_,span=Frame.place(c,s,plan,false,1)
    x,y,width=left+1,top,math.min(width,(span or width)-1)
  end
  Frame.protect(s,g,plan,turns,mirror)
  local stop=plan.primary_city_block and plan.primary_city_block.bounds.y1-plan.building_inset
  local nodes,remaining={},{}
  local slot_width,slot_height=0,0
  for _,node in ipairs(plan.nodes)do
    local p=c.machines[node.machine]
    slot_width=math.max(slot_width,p.tile_width+3)
    slot_height=math.max(slot_height,p.tile_height+3)
    nodes[node.id]=node;remaining[node.id]=node.count
  end
  local function add(node,px,py)
    local p=c.machines[node.machine]
    local recipe=p.type~='furnace' and node.recipe or nil
    g:add(p.name,px,py,0,{recipe=recipe,tags={afp_process=node.recipe,afp_manual_slot=node.id}})
    remaining[node.id]=remaining[node.id]-1
  end
  for _,spec in ipairs(old or{})do
    local key=spec.tags.afp_manual_slot
    if remaining[key] and remaining[key]>0 then
      local px,py=U.rotate(spec.position.x-plan.project_offset.x,spec.position.y-plan.project_offset.y,(4-turns)%4)
      add(nodes[key],px,mirror and-py or py)
    end
  end
  local columns=math.floor((width+3)/slot_width)
  if columns<1 then U.fail('manual-plot-space')end
  local index=0
  A.order(plan)
  for _,node in ipairs(plan.nodes)do
    local p=c.machines[node.machine]
    while remaining[node.id]>0 do
      local left=x+index%columns*slot_width
      local top=y+math.floor(index/columns)*slot_height
      index=index+1
      if stop and top+p.tile_height>stop then U.fail('manual-plot-space')end
      local clear=true
      for dx=0,p.tile_width-1 do for dy=0,p.tile_height-1 do
        if not g:free(left+dx,top+dy)then clear=false end
      end end
      if clear then add(node,left+p.tile_width/2,top+p.tile_height/2)end
    end
  end
  plan.production_rows={};plan.layout_stats={production_rows=math.ceil(index/columns)}
  local electric=false
  for _,entity in ipairs(g.electric)do if prototypes.entity[entity.name].electric_energy_source_prototype then electric=true;break end end
  plan.manual_power=electric
  local work={g=g,plan=plan,events={},connections={},special={},equipment={},turns=turns,mirror=mirror,stage='power'}
  Progress.event(work,'machines',1)
  return work
end

return M
