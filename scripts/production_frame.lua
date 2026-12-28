local U=require('scripts.util')
local Grid=require('scripts.grid')
local Paving=require('scripts.paving')
local G=require('scripts.geometry')
local Inputs=require('scripts.inputs')
local F={}
local function legacy(s)
  for key,value in pairs(s)do if type(key)=='string'and key:match('^_legacy_')and value then return true end end
end
local function cell(x,y,offset,turns,mirror)
  x,y=U.rotate(x-offset.x,y-offset.y,(4-turns)%4)
  return G.cell(math.floor(x),math.floor(mirror and -y or y))
end
function F.protect(s,g,plan,turns,mirror)
  local context=s._project
  local origin=context and context.origin or s.port_origin
  if not origin then return end
  local offset=plan.project_offset or context and context.offset
    or plan.local_bounds and Inputs.offset(origin,s,plan.local_bounds,plan.orientation)
  if not offset then return end
  if s._growth_poles then
    g.existing_tiles={}
    for _,position in ipairs(s._growth_poles)do
      g.existing_tiles[cell(position.x,position.y,offset,turns,mirror)]=true
    end
  end
  if s.snap_grid or legacy(s)then return end
  g.controller_cell=cell(origin.x,origin.y,offset,turns,mirror)
  if g.occupied[g.controller_cell]then U.fail('controller-clearance')end
end
function F.prepare(s,plan,turns,mirror)
  if legacy(s)then return end
  local context=s._project
  -- Historical malls retain their existing intake-driven frame during migration.
  if not plan.rate_search and context then
    if context.production_frame==false or(context.revision or 0)>0 and not context.production_frame and(context.layout_revision or 0)<52 then return end
  end
  local origin=s._project and s._project.origin or s.port_origin or(s.snap_grid and{x=.5,y=.5})
  if not origin then return end
  -- This frame is independent of both saved and newly selected world sockets.
  local x,y=U.rotate(4.5,mirror and-3.5 or 3.5,turns)
  plan.project_offset={x=origin.x+x,y=origin.y+y}
  plan.fixed_production=true
  plan.production_anchor={x=-4.5,y=-3.5}
end
function F.place(c,s,plan,fluid,bay)
  plan.production_frame_placed=true
  local anchor=plan.production_anchor
  local x=math.floor(anchor.x+4.5+1e-6)
  -- Leave the controller and the gap outside the two-tile perimeter paving.
  local front=math.ceil(anchor.y+.5-1e-6)+Paving.width+1
  local available
  if Paving.grid_roads(s)then
    local primary=Grid.primary(c,s,plan,plan.orientation.turns,plan.orientation.mirror)
    plan.primary_city_block=primary;plan.service_corner=Grid.service_corner(c,s,primary)
    local bounds=primary.bounds;local margin=Paving.road_width/2
    -- Fluid manifolds need a free bypass beside their boundary pipe.
    local inset=margin+1;local approach=fluid and 3 or 0
    x=bounds.x0+inset+approach;front=bounds.y0+inset
    plan.grid_strip={axis='x',line=bounds.x0};plan.grid_front={axis='y',line=bounds.y0,value=bounds.y0+margin}
    plan.building_setback=1;plan.building_inset=inset
    available=primary.size-2*inset-approach
  end
  plan.production_clearance=bay
  plan.production_start=front+bay
  return x,front+bay,front,available
end
function F.align(c,s,g,plan,turns,mirror)
  if not s.snap_grid or plan.production_frame_placed or legacy(s)then return end
  local primary=Grid.primary(c,s,plan,turns,mirror);local inset=Paving.road_width/2+1
  local dx=primary.bounds.x0+inset-g.minx;local dy=primary.bounds.y0+inset-g.miny
  local x,y=U.rotate(dx,mirror and-dy or dy,turns)
  plan.project_offset=plan.project_offset or{x=0,y=0}
  plan.project_offset.x=plan.project_offset.x+x;plan.project_offset.y=plan.project_offset.y+y
  primary=Grid.primary(c,s,plan,turns,mirror)
  plan.primary_city_block=primary;plan.service_corner=Grid.service_corner(c,s,primary)
  plan.grid_strip={axis='x',line=primary.bounds.x0};plan.grid_front={axis='y',line=primary.bounds.y0,value=primary.bounds.y0+2}
  plan.building_setback=1;plan.building_inset=inset
end
function F.finish(c,s,g,plan,turns,mirror)
  if legacy(s)then return end
  local offset=plan.project_offset
  if not offset then return end
  local function clear(x,y)
    return not g.occupied[cell(x,y,offset,turns,mirror)]
      and Paving.controller_clear(plan.tiles,x-offset.x,y-offset.y)
  end
  if plan.primary_city_block then
    plan.controller_position=Grid.controller_corner(c,s,plan.primary_city_block,clear)
    plan.service_corner=nil
  else
    local origin=s._project and s._project.origin or s.port_origin
    if origin and not clear(origin.x,origin.y)then U.fail('controller-clearance')end
  end
end
return F
