-- A deliberately bounded, deterministic steam plant.  Each additional cell
-- appends one boiler and two engines; existing entities keep their positions.
-- The inlet ends are exposed for the caller to connect to real supplies.
local Grid=require('scripts.grid')
local G=require('scripts.geometry')
local U=require('scripts.util')
local Paving=require('scripts.paving')
local E={}

function E.prepare(options)
  options=options or {}
  local count=options.boilers
  if type(count)~='number' or count%1~=0 or count<1 or count>8 then
    error('Steam city block requires between 1 and 8 boilers.',0)
  end
  return {mode='energy',generation={kind='steam',boilers=count},snap_grid=true,
    roboports=false,paving='stone-brick'}
end

function E.plan(c,s)
  if not s.generation or s.generation.kind~='steam' then error('Unsupported energy project.',0) end
  local validated=E.prepare{boilers=s.generation.boilers}
  local count=validated.generation.boilers
  local plan={project_offset={x=0,y=0},orientation={turns=0,mirror=false},layout_strategy='energy-steam',
    layout_revision=1,project_inputs={},roboports={},grid_ports={}}
  local primary=Grid.primary(c,s,plan,0,false)
  local b=primary.world_bounds
  if primary.size<50 then error('Steam city block requires a grid of at least 50 tiles.',0) end
  local controller=Grid.controller_corner(c,s,primary)
  plan.controller_position=controller
  plan.primary_city_block=primary
  plan.city_blocks={bounds={x0=b.x0,y0=b.y0,x1=b.x1,y1=b.y1}}
  local g=G.new()
  local y=b.y0+16
  local start=b.x0+7.5
  local engine_positions={}
  local previous={}
  local function add(name,x,cy,d,extra,key) return g:add(name,x,cy,d,extra,key) end
  -- Water enters from the west; no offshore pump is placed in the plot.
  add('pipe',start-2,y+.5,0,nil,'fluid:water')
  for i=0,count-1 do
    local x=start+5*i
    if i>0 then
      add('pipe',x-3,y+.5,0,nil,'fluid:water')
      add('pipe',x-2,y+.5,0,nil,'fluid:water')
    end
    add('boiler',x,y,0)
    add('steam-engine',x,y-3.5,0)
    add('steam-engine',x,y-8.5,0)
    engine_positions[#engine_positions+1]={x=x,y=y-3.5}
    engine_positions[#engine_positions+1]={x=x,y=y-8.5}
    -- The plant must start from a completely dead electric network.
    add('burner-inserter',x,y+1.5,8)
    local above
    for row,py in ipairs({y-8.5,y-2.5,y+3.5}) do
      local pole=add('small-electric-pole',x+2,py,0)
      local copper=defines.wire_connector_id.pole_copper
      if above then g:wire(above,copper,pole,copper) end
      if previous[row] then g:wire(previous[row],copper,pole,copper) end
      previous[row]=pole;above=pole
    end
  end
  for x=start-2,start+5*(count-1) do add('transport-belt',x,y+2.5,4,nil,'item:coal') end
  local counts={};for _,e in ipairs(g.entities)do U.add(counts,e.name,1)end
  plan.entities=g.entities;plan.counts=counts
  plan.local_bounds={x0=b.x0,y0=b.y0,x1=b.x1,y1=b.y1}
  plan.production_bounds=U.copy(plan.local_bounds)
  plan.bounds={width=primary.size,height=primary.size}
  plan.energy={kind='steam',boilers=count,engines=count*2,nominal_power_watts=count*1800000,
    water_inlet={x=start-2,y=y+.5},fuel_inlet={x=start-2,y=y+2.5},engine_positions=engine_positions}
  -- The shared road belongs to the city grid, and must leave a one-tile
  -- controller clearance.  The pump and connecting pipes are outside it.
  local tile=Paving.material(c,s).place_as_tile_result.result.name
  plan.tiles={}
  for x=b.x0-2,b.x1+1 do for ty=b.y0-2,b.y1+1 do
    if (x<b.x0+2 or x>=b.x1-2 or ty<b.y0+2 or ty>=b.y1-2)
      and (math.abs(x-math.floor(controller.x))>1 or math.abs(ty-math.floor(controller.y))>1) then
      plan.tiles[#plan.tiles+1]={name=tile,position={x=x,y=ty}}
    end
  end end
  return plan
end
return E
