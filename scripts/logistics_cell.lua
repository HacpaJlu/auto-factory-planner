local U=require('scripts.util')
local G=require('scripts.geometry')
local I=require('scripts.inserters')
local Central=require('scripts.central_spine')
local Paving=require('scripts.paving')
local L={}

local plate='item:iron-plate'
local copper='item:copper-plate'
local gear='item:iron-gear-wheel'
local wire='item:copper-cable'
local circuit='item:electronic-circuit'
local inserter='item:inserter'
local belt='item:transport-belt'
local science='item:logistic-science-pack'
local feed={plate,gear}
local recipes={
  ['copper-cable']={input={[copper]=1},output={[wire]=2}},
  ['electronic-circuit']={input={[wire]=3,[plate]=1},output={[circuit]=1}},
  ['iron-gear-wheel']={input={[plate]=2},output={[gear]=1}},
  ['inserter']={input={[circuit]=1,[plate]=1,[gear]=1},output={[inserter]=1},max=2},
  ['transport-belt']={input={[plate]=1,[gear]=1},output={[belt]=2}},
  ['logistic-science-pack']={input={[inserter]=1,[belt]=1},output={[science]=1},max=6}
}
local function same(actual,expected)
  for key,amount in pairs(expected)do if actual[key]~=amount then return false end end
  for key in pairs(actual)do if not expected[key]then return false end end
  return true
end
local function output_settings(prototype,key)
  if prototype.filter_count==0 then return{use_filters=false}end
  local _,name=U.split(key)
  return{use_filters=true,filters={{index=1,name=name,quality='normal',comparator='='}}}
end
local function choose(c,pool,load)
  for count=1,load.slots or 1 do
    for _,prototype in ipairs(pool)do
      local capacity=math.huge
      for _,key in ipairs(load.keys)do
        capacity=math.min(capacity,load.direct and I.direct_capacity(prototype,c,key)or I.capacity(prototype,c,key,#load.keys))
      end
      if count*capacity>=load.rate-1e-6 then
        load.prototype=prototype;load.count=count
        return true
      end
    end
  end
  return false
end
function L.spec(c,s,plan,transport)
  if not(s.snap_grid and s.growth_direction)or s.input_rows=='single' or #plan.nodes~=6
    or #plan.targets~=1 or plan.targets[1].key~=science or #plan.ports~=3 or (Paving.limit(s)or 46)<34 then return end
  local nodes={}
  for _,node in ipairs(plan.nodes)do
    local recipe=recipes[node.recipe];local machine=c.machines[node.machine]
    if not recipe or nodes[node.recipe]or node.count>(recipe.max or 1)or node.fuel or node.productivity~=0
      or machine.tile_width~=3 or machine.tile_height~=3 or not same(node.input,recipe.input)or not same(node.output,recipe.output)then return end
    nodes[node.recipe]=node
  end
  for _,port in ipairs(plan.ports)do
    if port.kind=='in'and port.key~=plate and port.key~=copper or port.kind=='out'and port.key~=science then return end
  end
  local banks=Central.spec(c,s,nodes['logistic-science-pack'],transport)
  if not banks then return end
  local circuit_rate=nodes['electronic-circuit'].crafts
  local gear_rate=nodes['iron-gear-wheel'].crafts
  local belt_rate=2*nodes['transport-belt'].crafts
  local inserter_rate=nodes.inserter.crafts/nodes.inserter.count
  local loads={
    copper={keys={copper},rate=nodes['copper-cable'].crafts},
    wire={keys={wire},rate=3*circuit_rate,direct=true},
    circuit_iron={keys={plate},rate=circuit_rate},
    gear_iron={keys={plate},rate=2*gear_rate,slots=3},
    gear_out={keys={gear},rate=gear_rate},
    belt_in={keys=feed,rate=belt_rate,slots=2},
    belt_out={keys={belt},rate=belt_rate},
    circuit_out={keys={circuit},rate=inserter_rate,direct=true},
    inserter_in={keys=feed,rate=2*inserter_rate,slots=2},
    inserter_out={keys={inserter},rate=inserter_rate}
  }
  local pool=I.adjacent(c)
  for _,load in pairs(loads)do if not choose(c,pool,load)then return end end
  return{nodes=nodes,banks=banks,loads=loads}
end

function L.build(c,spec,equipment)
  local g=G.new()
  local nodes=spec.nodes
  local product=nodes['logistic-science-pack']
  local rows,last_input,last_output,feed_y,output_y=Central.banks(g,product,c.machines[product.machine],spec.banks,{x=14,y=0})
  for _,row in ipairs(rows)do for _,id in ipairs(row.output_inserters)do
    local arm=g.entities[id];local properties=output_settings(prototypes.entity[arm.name],science)
    arm.use_filters=properties.use_filters;arm.filters=properties.filters
  end end
  local links={}
  local function machine(recipe,x,y)
    local node=nodes[recipe]
    local entity=g:add(node.machine,x+1.5,y+1.5,0,{recipe=recipe,recipe_quality='normal'})
    local row={node=node.id,recipe=recipe,count=1,machines={entity.entity_number},input_inserters={},output_inserters={},
      crafts_per_machine=node.crafts/node.count,bounds={x0=x,y0=y,x1=x+3,y1=y+3}}
    rows[#rows+1]=row
    return row,node
  end
  local function conveyor(x,y,d,keys)
    g:tile(equipment.belt.name,x,y,d*4,nil,keys)
  end
  local function arms(row,side,x,y,d,name)
    local load=spec.loads[name];local prototype=load.prototype
    local first
    for i=0,load.count-1 do
      local properties=side=='output_inserters'and not load.direct and output_settings(prototype,load.keys[1])or{use_filters=false}
      local e=g:tile(prototype.name,x+i,y,d*4,properties,load.keys)
      row[side][#row[side]+1]=e.entity_number
      first=first or e.entity_number
    end
    return first
  end
  local function transfer(source,target,x,y,d,name)
    local load=spec.loads[name]
    local arm=arms(source,'output_inserters',x,y,d,name)
    target.input_inserters[#target.input_inserters+1]=arm
    links[#links+1]={key=load.keys[1],source=source.machines[1],target=target.machines[1],inserter=arm,rate=load.rate}
  end

  local cable,cable_node=machine('copper-cable',4,2)
  local chips,chips_node=machine('electronic-circuit',4,6)
  conveyor(5,0,2,copper)
  arms(cable,'input_inserters',5,1,0,'copper')
  transfer(cable,chips,5,5,0,'wire')
  arms(chips,'input_inserters',4,9,2,'circuit_iron')

  -- Side-load gears and iron onto opposite lanes. This single feed supplies
  -- the gear, circuit, belt and inserter assemblers from both sides.
  for y=0,9 do conveyor(-4,y,2,plate)end
  local wheels,wheels_node=machine('iron-gear-wheel',0,12)
  arms(wheels,'input_inserters',0,11,0,'gear_iron')
  arms(wheels,'output_inserters',-1,13,1,'gear_out')
  conveyor(-2,13,3,gear);conveyor(-3,13,3,gear)
  for y=11,13 do conveyor(-4,y,0,gear)end
  local belts,belts_node=machine('transport-belt',8,12)
  arms(belts,'input_inserters',9,11,0,'belt_in')
  arms(belts,'output_inserters',11,13,3,'belt_out')
  for x=-4,10 do conveyor(x,10,1,feed)end
  conveyor(12,13,0,belt)
  for y=feed_y+1,12 do conveyor(12,y,0,belt)end

  local function inserters(x,transfer_x,d)
    local row=machine('inserter',x,6)
    transfer(chips,row,transfer_x,7,d,'circuit_out')
    arms(row,'input_inserters',x+1,9,2,'inserter_in')
    arms(row,'output_inserters',x+1,5,2,'inserter_out')
  end
  inserters(8,7,3)
  if nodes.inserter.count==2 then
    inserters(0,3,1)
    for x=1,2 do conveyor(x,feed_y,1,inserter)end
    g:tile(equipment.underground.name,3,feed_y,4,{type='input'},inserter)
    g:tile(equipment.underground.name,7,feed_y,4,{type='output'},inserter)
    g:tunnel('item',3,feed_y,7,feed_y)
    conveyor(8,feed_y,1,inserter)
  end
  for x=9,11 do conveyor(x,feed_y,1,inserter)end
  for x=12,last_input do conveyor(x,feed_y,1,spec.banks.inputs)end
  local exit=math.max(last_input+2,last_output+1)
  for x=16,exit-1 do conveyor(x,output_y,1,science)end
  conveyor(exit,output_y,0,science)
  local terminals={}
  local function socket(key,x,y,d,rate,produce)
    local id='logistics/'..key
    g:reserve(x,y,id)
    terminals[#terminals+1]={key=key,port={x=x,y=y,d=d,plain=true,id=id},rate=rate,produce=produce}
  end
  socket(plate,-4,-1,2,2*wheels_node.crafts+chips_node.crafts+belts_node.crafts+nodes.inserter.crafts)
  socket(copper,5,-1,2,cable_node.crafts)
  socket(science,exit,feed_y,0,product.crafts,true)
  return{g=g,rows=rows,links=links,terminals=terminals,straight_cell=true}
end
return L
