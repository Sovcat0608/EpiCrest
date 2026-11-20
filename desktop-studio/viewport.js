// All positions are normalised against the live ModelScene viewport by the Lua host.
const atlases=new Map(), actors=new Map(), errors=new Set();
let graphics, currentBank, pendingBank, lastRows;
function atlas(name,bank=currentBank){
  if(atlases.has(name))return atlases.get(name);
  const record={texture:null,bank};atlases.set(name,record);
  fetch('/Media/'+encodeURIComponent(name)).then(async response=>{
    if(!response.ok)throw Error('Missing atlas '+name);
    const bytes=new Uint8Array(await response.arrayBuffer()), view=new DataView(bytes.buffer);
    const w=view.getUint16(12,true),h=view.getUint16(14,true),start=18+bytes[0];
    if(bytes[2]!==2||bytes[16]!==32||!(bytes[17]&32)||start+w*h*4!==bytes.length)throw Error('Unsupported atlas '+name);
    if(atlases.get(name)!==record)return;
    const gl=Module.ctx||getContext('webgl2'),pixels=bytes.subarray(start);
    for(let i=0;i<pixels.length;i+=4){
      const blue=pixels[i],a=pixels[i+3]/255;
      pixels[i]=Math.round(pixels[i+2]*a);pixels[i+1]=Math.round(pixels[i+1]*a);pixels[i+2]=Math.round(blue*a);
    }
    record.texture=gl.createTexture();gl.activeTexture(gl.TEXTURE0);gl.bindTexture(gl.TEXTURE_2D,record.texture);
    gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
    for(const k of [gl.TEXTURE_MAG_FILTER,gl.TEXTURE_MIN_FILTER])gl.texParameteri(gl.TEXTURE_2D,k,gl.LINEAR);
    for(const k of [gl.TEXTURE_WRAP_S,gl.TEXTURE_WRAP_T])gl.texParameteri(gl.TEXTURE_2D,k,gl.CLAMP_TO_EDGE);
  }).catch(e=>{if(atlases.get(name)===record){record.error=e.message;errors.add(e.message);}});
  return record;
}
function retainBanks(gl,active,pending){
  for(const [name,a] of atlases){
    if(a.bank===active||a.bank===pending)continue;
    if(a.texture)gl.deleteTexture(a.texture);
    atlases.delete(name);
  }
}
function chooseFrame(gl,s){
  if(s.bank!==pendingBank){
    pendingBank=s.bank;
    retainBanks(gl,currentBank,pendingBank);
  }
  if(currentBank===s.bank)return s;
  const sameCrest=currentBank && currentBank.slice(0,currentBank.lastIndexOf(':'))===s.bank.slice(0,s.bank.lastIndexOf(':'));
  if(sameCrest && lastRows){
    // Keep the last complete pose, with its original UVs and camera, until
    // the visible pages for the resized crest have reached the GPU.
    const pages=s.rows.filter(r=>r.file&&r.alpha>0).map(r=>atlas(r.file,s.bank));
    if(pages.some(a=>!a.texture&&!a.error))return {...s,bank:currentBank,rows:lastRows};
  }
  currentBank=s.bank;
  lastRows=null;
  retainBanks(gl,currentBank,currentBank);
  return s;
}
function program(gl){
  const p=gl.createProgram();
  for(const [type,src] of [[gl.VERTEX_SHADER,`#version 300 es
  uniform vec4 rect,coords;out vec2 uv;void main(){
    vec2 v=vec2(gl_VertexID&1,gl_VertexID>>1);
    uv=mix(coords.xy,coords.zw,v);vec2 pos=rect.xy+v*rect.zw;
    gl_Position=vec4(pos*vec2(2.,-2.)+vec2(-1.,1.),0.,1.);}`],
  [gl.FRAGMENT_SHADER,`#version 300 es
  precision highp float;uniform sampler2D image;uniform vec2 paint;in vec2 uv;out vec4 color;
  void main(){vec4 c=texture(image,uv);c.rgb=mix(c.rgb,vec3(dot(c.rgb,vec3(.299,.587,.114))),paint.y);color=c*paint.x;}`]]){
    const s=gl.createShader(type);gl.shaderSource(s,src);gl.compileShader(s);gl.attachShader(p,s);gl.deleteShader(s);
  }
  gl.linkProgram(p);if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw Error(gl.getProgramInfoLog(p));
  return {p,vao:gl.createVertexArray(),rect:gl.getUniformLocation(p,'rect'),uv:gl.getUniformLocation(p,'coords'),paint:gl.getUniformLocation(p,'paint')};
}
function camera(r,aspect){
  const [fx,fy,fz,rx,ry,rz,ux,uy,uz]=r.basis;
  const eye=r.eye.map((v,i)=>(v-r.pos[i])/r.scale);
  const dot=(x,y,z)=>x*eye[0]+y*eye[1]+z*eye[2];
  const view=[rx,ux,-fx,0,ry,uy,-fy,0,rz,uz,-fz,0,-dot(rx,ry,rz),-dot(ux,uy,uz),dot(fx,fy,fz),1];
  const [x,y,w,h]=r.rect,n=r.near/r.scale,f=r.far/r.scale,sy=h/Math.tan(r.fov/2);
  const proj=[sy/aspect,0,0,0,0,sy,0,0,1-2*(x+w/2),2*(y+h/2)-1,-(f+n)/(f-n),-1,0,0,-2*f*n/(f-n),0];
  return {values:[...view,...proj,...eye,ux,uy,uz]};
}
function desktopFrame(s){
  if(!window.engineReady)return {ready:false};
  Module._desktopSyncFrames();
  const gl=Module.ctx||getContext('webgl2'), w=Math.max(1,Math.round(innerWidth*devicePixelRatio)),h=Math.max(1,Math.round(innerHeight*devicePixelRatio));
  if(canvas.width!==w||canvas.height!==h){canvas.width=w;canvas.height=h;Module._setSceneSize(w,h);}
  s=chooseFrame(gl,s);
  const wanted=new Map(s.rows.filter(r=>r.model).map(r=>[r.id,r]));
  for(const [id,a] of actors)if(wanted.get(id)?.model!==a.model){if(a.handle)remove(a.handle);actors.delete(id);}
  for(const [id,r] of wanted){
    if(!actors.has(id)){
      const a={model:r.model,handle:0};actors.set(id,a);
      fetch('/api/model?id='+r.model).then(async res=>{if(!res.ok)throw Error((await res.json()).error);
        if(actors.get(id)===a){a.handle=create(r.model);if(!a.handle)throw Error('Effect scene limit');}
      }).catch(e=>{a.failed=true;errors.add(r.model+' · '+e.message);});
    }
    const a=actors.get(id);
    if(a.handle){
      // A game-sized playfield can be 4K. Allocate each ModelScene at its own
      // physical pixel extent rather than one full-screen FBO per spell.
      const [x,y,rw,rh]=r.rect;
      // Clip in physical pixels first. Preserve the original off-axis projection
      // even when just a sliver of a ModelScene intersects the playfield.
      const left=Math.max(0,Math.min(w,Math.floor(x*w))),top=Math.max(0,Math.min(h,Math.floor(y*h)));
      const tw=Math.max(1,Math.min(w,Math.ceil((x+rw)*w))-left);
      const th=Math.max(1,Math.min(h,Math.ceil((y+rh)*h))-top);
      const ox=left/w,oy=top/h;
      a.targetRect=[ox,oy,tw/w,th/h];
      const localRect=[(x-ox)*w/tw,(y-oy)*h/th,rw*w/tw,rh*h/th];
      Module._studioTargetSize(a.handle,tw,th);
      configure(a.handle,camera({...r,rect:localRect},tw/th),r.alpha,r.desat);
      if(debug(a.handle)[0]>=0 && a.epoch!==r.epoch){Module._desktopSequence(a.handle,r.seq);a.epoch=r.epoch;}
    }
  }
  order([]);
  Module._studioFrame(s.paused?0:s.dt,w,h);
  graphics=graphics||program(gl);
  gl.bindFramebuffer(gl.FRAMEBUFFER,null);gl.viewport(0,0,w,h);gl.disable(gl.SCISSOR_TEST);
  gl.disable(gl.DEPTH_TEST);gl.disable(gl.CULL_FACE);gl.enable(gl.BLEND);gl.blendEquation(gl.FUNC_ADD);gl.blendFunc(gl.ONE,gl.ONE_MINUS_SRC_ALPHA);
  gl.clearColor(...s.bg,1);gl.clear(gl.COLOR_BUFFER_BIT);gl.useProgram(graphics.p);gl.bindVertexArray(graphics.vao);gl.activeTexture(gl.TEXTURE0);
  let drawn=0,artComplete=true;
  for(const r of s.rows){
    if(r.alpha<=0)continue;
    let tex;
    if(r.model){const a=actors.get(r.id);if(!a?.handle)continue;Module._studioShareTarget(a.handle);tex=Module.desktopTarget;}
    else {tex=atlas(r.file).texture;if(!tex)artComplete=false;}
    if(!tex)continue;
    // The native scene has deliberate particle room, bounded by its actual viewport.
    gl.bindTexture(gl.TEXTURE_2D,tex);gl.uniform4fv(graphics.rect,r.model?actors.get(r.id).targetRect:r.rect);
    gl.uniform4fv(graphics.uv,r.model?[0,1,1,0]:r.uv);gl.uniform2f(graphics.paint,r.alpha,r.desat);
    gl.drawArrays(gl.TRIANGLE_STRIP,0,4);gl.disable(gl.SCISSOR_TEST);drawn++;
  }
  if(artComplete)lastRows=s.rows;
  if(s.meter){
    const [x,y,width,height]=s.meter.rect;
    gl.enable(gl.SCISSOR_TEST);
    for(const [fraction,color] of [[1,[.06,.04,.12]],[s.meter.value,s.meter.color]]){
      gl.scissor(Math.round(x*w),Math.round((1-y-height)*h),Math.round(width*w*fraction),Math.max(1,Math.round(height*h)));
      gl.clearColor(...color.slice(0,3),1);gl.clear(gl.COLOR_BUFFER_BIT);
    }
    gl.disable(gl.SCISSOR_TEST);
  }
  gl.bindVertexArray(null);gl.useProgram(null);gl.bindTexture(gl.TEXTURE_2D,null);
  const all=[...actors.values()],models=all.filter(a=>a.epoch!==undefined).length;
  return {ready:true,bank:s.bank,artReady:artComplete&&s.bank===pendingBank,castReady:models+all.filter(a=>a.failed).length===all.length,
    drawn,models,error:[...errors][0]};
}
