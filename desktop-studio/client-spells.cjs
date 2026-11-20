// Read the verified public section of the installed Forever WDC5 tables.
// Field indices below are tied to layout hashes from WoWDBDefs.
function table(casc,id,layout){
  const key=casc.key(id), b=casc.readEncoded(casc.encodingKey(key),true);
  const u=p=>b.readUInt32LE(p);
  if(b.toString('ascii',0,4)!=='WDC5'||u(156)!==layout||b.readBigUInt64LE(204)!==0n||
     !(b.readUInt16LE(172)&4)||u(236)!==0)throw Error('Unsupported client spell table '+id);
  const count=u(216),stride=u(144),start=u(212),strings=start+count*stride;
  const ids=strings+u(220),copies=ids+u(228),relations=copies+8*u(240);
  const header=204+40*u(200)+4*u(140),fields=[];
  let palette=header+u(188),common=palette+u(196);
  for(let i=0;i<u(140);i++){
    const p=header+24*i, type=u(p+8),extra=u(p+4);
    const field={offset:b.readUInt16LE(p),bits:b.readUInt16LE(p+2),type,base:u(p+12),palette,overrides:new Map()};
    if(type===3||type===4)palette+=extra;
    if(type===2){
      for(let j=0;j<extra;j+=8)field.overrides.set(u(common+j),u(common+j+4));
      common+=extra;
    }
    fields.push(field);
  }
  function value(row,col){
    const f=fields[col];
    if(f.type===2)return f.overrides.get(u(ids+4*row))??f.base;
    const offset=f.offset%8,n=Math.ceil((f.bits+offset)/8);
    if(n>6)throw Error('Unsupported spell field');
    const v=Math.floor(b.readUIntLE(start+row*stride+(f.offset>>3),n)/2**offset)%2**f.bits;
    if(f.type===3)return u(f.palette+4*v);
    return f.type===5&&v>=2**(f.bits-1)?v-2**f.bits:v;
  }
  function index(fn){
    const result=new Map();
    for(let i=0;i<count;i++)result.set(u(ids+4*i),fn(i));
    for(let i=copies;i<relations;i+=8)result.set(u(i),result.get(u(i+4)));
    return result;
  }
  function name(row){
    const field=start+row*stride;
    const pos=field+b.readInt32LE(field)-(u(136)-count)*stride;
    if(pos<strings||pos>=ids)return '';
    const end=b.indexOf(0,pos);
    return end>=pos&&end<ids?b.toString('utf8',pos,end):'';
  }
  return {value,index,name,parents(fn){
    for(let i=0;i<u(relations);i++)fn(u(relations+12+i*8),u(relations+16+i*8));
  }};
}
const uiIDs=[130841,130828,130825,130874,137012,615960,134400,136500,136501,130751,130755];
function spellData(casc){
  const misc=table(casc,1003144,0x434b3607),casts=table(casc,1134089,0x75b6bd3a);
  const durations=table(casc,1137828,0x4fdf0951),names=table(casc,1990283,0x782ee721);
  const cast=casts.index(i=>casts.value(i,0)|0),duration=durations.index(i=>durations.value(i,0)|0);
  const labels=names.index(names.name),spells=new Map(),assets=new Set(uiIDs);
  misc.parents((id,i)=>{
    const difficulty=misc.value(i,1);
    if(difficulty&&spells.has(id))return;
    const icon=misc.value(i,10);
    if(icon>0)assets.add(icon);
    spells.set(id,{id,name:labels.get(id)||'',icon,castMs:cast.get(misc.value(i,2))??0,
      durationMs:duration.get(misc.value(i,3))??0});
  });
  const byName=new Map();
  for(const spell of spells.values()){
    const key=spell.name.trim().toLowerCase(),prev=byName.get(key);
    if(key && spell.icon && (!prev||spell.id<prev.id))byName.set(key,spell);
  }
  return {spells,assets,byName};
}
module.exports={spellData,uiIDs};
