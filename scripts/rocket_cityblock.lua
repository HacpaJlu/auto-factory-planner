-- A rocket silo produces launch products at a cargo pad, not on a normal
-- assembler output belt. Keep this layout distinct from ordinary recipes.
local Grid=require('scripts.grid')
local G=require('scripts.geometry')
local U=require('scripts.util')
local Paving=require('scripts.paving')
local R={}

function R.prepare()
  return {mode='rocket',snap_grid=true,roboports=false,paving='stone-brick',growth_direction=1}
end

function R.plan(c,s)
  local plan={project_offset={x=0,y=0},orientation={turns=0,mirror=false},layout_strategy='rocket-silo',
    layout_revision=1,project_inputs={},roboports={},grid_ports={}}
  local primary=Grid.primary(c,s,plan,0,false)
  if primary.size<50 then error('Rocket city block requires a grid of at least 50 tiles.',0) end
  local b=primary.world_bounds
  local controller=Grid.controller_corner(c,s,primary)
  plan.controller_position=controller;plan.primary_city_block=primary
  plan.city_blocks={bounds={x0=b.x0,y0=b.y0,x1=b.x1,y1=b.y1}}
  local g=G.new()
  local function add(name,x,y,d,extra,key)return g:add(name,b.x0+x,b.y0+y,d,extra,key)end
  local silo=add('rocket-silo',25.5,25.5,0)
  local pad=add('cargo-landing-pad',38,38,0)
  local ports={}
  local function belt(x,y,d,key,port,kind)
    local tags=port and {tags={afp_port={key=key,kind=kind or 'in',rate=0,section=1,index=1}}} or nil
    local e=add('transport-belt',x,y,d,tags,key)
    if port then ports[#ports+1]={key=key,kind=kind or 'in',rate=0,position=U.copy(e.position)} end
  end
  local inputs={
    {key='item:processing-unit',arm={25.5,20.5,0},axis='y',fixed=25.5,first=4,last=19,d=8},
    {key='item:low-density-structure',arm={20.5,25.5,12},axis='x',fixed=25.5,first=4,last=19,d=4},
    {key='item:rocket-fuel',arm={30.5,25.5,4},axis='x',fixed=25.5,first=31,last=45,d=12},
    {key='item:satellite',arm={27.5,30.5,8},axis='y',fixed=27.5,first=31,last=45,d=0},
  }
  for _,p in ipairs(inputs) do
    add('fast-inserter',p.arm[1],p.arm[2],p.arm[3])
    for n=p.first,p.last do
      local x,y=p.axis=='x' and n+.5 or p.fixed,p.axis=='y' and n+.5 or p.fixed
      local terminal=(p.d==4 or p.d==8) and n==p.first or (p.d==0 or p.d==12) and n==p.last
      belt(x,y,p.d,p.key,terminal)
    end
  end
  add('fast-inserter',42.5,38.5,12)
  for x=43,45 do belt(x+.5,38.5,4,'item:space-science-pack',x==45,'out') end
  local poles={}
  for _,p in ipairs({{26.5,18.5},{20.5,21.5},{18.5,27.5},{31.5,23.5},
                      {33.5,29.5},{29.5,32.5},{32.5,34.5},{36.5,32.5},{42.5,36.5}}) do
    poles[#poles+1]=add('small-electric-pole',p[1],p[2],0)
  end
  local copper=defines.wire_connector_id.pole_copper
  for _,edge in ipairs({{1,2},{2,3},{1,4},{4,5},{5,6},{6,7},{7,8},{8,9}}) do
    g:wire(poles[edge[1]],copper,poles[edge[2]],copper)
  end
  local counts={};for _,e in ipairs(g.entities)do U.add(counts,e.name,1)end
  plan.entities=g.entities;plan.counts=counts;plan.ports=ports
  plan.rocket={silo=U.copy(silo.position),landing_pad=U.copy(pad.position)}
  plan.local_bounds=U.copy(b);plan.production_bounds=U.copy(b)
  plan.bounds={width=primary.size,height=primary.size}
  local tile=Paving.material(c,s).place_as_tile_result.result.name
  plan.tiles={}
  for x=b.x0-2,b.x1+1 do for y=b.y0-2,b.y1+1 do
    if (x<b.x0+2 or x>=b.x1-2 or y<b.y0+2 or y>=b.y1-2)
      and (math.abs(x-math.floor(controller.x))>1 or math.abs(y-math.floor(controller.y))>1) then
      plan.tiles[#plan.tiles+1]={name=tile,position={x=x,y=y}}
    end
  end end
  return plan
end

return R
