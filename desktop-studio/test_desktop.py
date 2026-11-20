"""Integration check against the local Forever install and the actual GPU viewport."""
import argparse
import json
import math
import tempfile
import time
from pathlib import Path
from PySide6.QtCore import QTimer
from PySide6.QtWidgets import QApplication, QComboBox, QDialogButtonBox, QLineEdit, QLabel
from studio import Assets, Studio, Runtime, unpacked

def check(snapshot=None):
    app = QApplication([])
    assets = Assets()
    def until(predicate, timeout=35):
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            app.processEvents()
            if predicate():
                return
            time.sleep(.01)
        raise AssertionError((window.last_result, window.status.text(), window.render_error))

    with tempfile.TemporaryDirectory() as folder:
        try:
            window = Studio(assets, Path(folder))
            window.show()
            until(lambda: window.last_result.get("drawn", 0) >= 12)
            assert not window.last_result.get("error"), window.last_result
            def js(expression):
                result=[]
                window.page.runJavaScript("JSON.stringify("+expression+")",0,result.append)
                until(lambda: bool(result))
                return json.loads(result[0])
            gpu=js("(()=>{const g=getContext('webgl2');return g.getParameter(g.getExtension('WEBGL_debug_renderer_info').UNMASKED_RENDERER_WEBGL)})()")
            stats=js("inspect()")
            print("GPU",gpu,"frame",stats,window.last_result,flush=True)
            host = window.host
            def physical_width():
                stage = window.runtime.interface()[1]
                row = next(row for row in window.runtime.scene(0)["rows"] if row.get("file"))
                return row["rect"][2]*stage[2]*host.panelPixels
            first_width = physical_width()
            config=host.p.crestPreview.config
            size,x,y,flip=config.size,config.x,config.y,config.flip
            for percent in (5,100,300,400,350,size):
                host.placeCrest(percent,x,y,flip)
                window.refresh()
                expected_bank=window.runtime.scene(0)["bank"]
                until(lambda: window.last_result.get("artReady") and
                      window.last_result.get("bank")==expected_bank and window.last_result.get("drawn",0)>10)
                assert abs(host.p.crestPreview.druidSister.host.width-243*percent/100)<.001
            print("Restoration resize verified at 5, 100, 300, 400 and 350 percent",flush=True)
            window.resize(1170,805)
            app.processEvents()
            window.refresh()
            assert abs(first_width-physical_width()) < .001
            window.resize(1370,920)
            window.refresh()
            host.trigger(16870,"Clearcasting","buff",5)
            layers=host.p.crestPreview.restorationSegments.layers
            assert all(layers[side+"Feathers"].response.kind=="channel" for side in ("left","right"))
            window.slots[0].click()
            until(lambda: layers.treant.response and layers.treant.response.kind=="channel")
            until(lambda: window.cast_bar.isVisible())
            until(lambda: not window.host.cast,8)
            assert layers.treant.response.kind=="impact"
            assert window.host.key() == ("DRUID","DRUID:restoration")
            assert assets.spell(5185)["name"]=="Healing Touch"
            assert assets.spell("healing touch")["id"]==5185
            assert window.bar_items()[1][3]==assets.spell(5185)["castMs"]/1000
            assert not window.slots[1].image.isNull()
            def check_measurement():
                dialog=app.activeModalWidget()
                layer=dialog.findChild(QComboBox).currentData()
                command,paste=dialog.findChildren(QLineEdit)
                assert len(command.text())<=255
                window.runtime.lua.compile(command.text().removeprefix("/run "))
                id_,x,y,width,art=host.registration(layer)
                paste.setText(f"EC1 {id_} {x*art:.8f} {y*art:.8f} {width*art:.8f} {art}")
                assert any(label.text().count("0.00 px")==4 for label in dialog.findChildren(QLabel))
                dialog.accept()
            QTimer.singleShot(0,check_measurement)
            window.compare_effect()
            # Observe actual color in each impact's own GPU target, excluding the crest.
            js("""(()=>{const draw=window.desktopFrame,gl=getContext('webgl2'),fb=gl.createFramebuffer();
            window.impactSamples=[];window.desktopFrame=s=>{
              const result=draw(s);
              for(const row of s.rows.filter(r=>[4417916,166703].includes(r.model)&&r.alpha>0)){
                const a=actors.get(row.id);if(!a?.handle)continue;
                Module._studioShareTarget(a.handle);gl.bindFramebuffer(gl.READ_FRAMEBUFFER,fb);
                gl.framebufferTexture2D(gl.READ_FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,Module.desktopTarget,0);
                const w=Math.round(a.targetRect[2]*canvas.width),h=Math.round(a.targetRect[3]*canvas.height);
                const pixels=new Uint8Array(w*h*4);
                gl.readPixels(0,0,w,h,gl.RGBA,gl.UNSIGNED_BYTE,pixels);
                let lit=0;for(let j=0;j<pixels.length;j+=16)if(pixels[j]+pixels[j+1]+pixels[j+2]>16)lit++;
                impactSamples.push([row.model,row.epoch,debug(a.handle)[1],lit]);
                gl.bindFramebuffer(gl.READ_FRAMEBUFFER,null);
              }return result;};return true})()""")
            for repeat in range(2):
                window.slots[1].click()
                until(lambda: host.cast and host.cast.id==5185)
                # Regrowth shares 166703. Only count the new Healing Touch intro
                # and the new impact epoch, even if the previous tail is visible.
                targets={fx.libraryProfile.fileID:fx for _,fx in host.p.crestPreview.addedEffectSlots.items()
                         if fx.libraryProfile.fileID in (4417916,166703)}
                starts={id_:fx.boundStarts or 0 for id_,fx in targets.items()}
                until(lambda: not host.cast,8)
                assert len(targets)==2 and all(fx.boundStarts==starts[id_]+1 for id_,fx in targets.items())
                epochs={id_:fx.nativeSmoke.slots[1].actor.animationStarts for id_,fx in targets.items()}
                def visible():
                    samples=js("impactSamples")
                    return {id_: [r for r in samples if r[0]==id_ and r[1]==epoch and r[3]>0]
                            for id_,epoch in epochs.items()}
                until(lambda: all(len(v)>=3 for v in visible().values()),5)
                observations=visible()
                print("Healing Touch",repeat+1,[rows[0] for rows in observations.values()],flush=True)
                js("(impactSamples.length=0)")
            print("Waiting room",len(window.host.waiting()),flush=True)
            def assign_clearcasting():
                dialog=app.activeModalWidget()
                picker=dialog.findChildren(QComboBox)[0]
                picker.setCurrentIndex(picker.findText("Clearcasting"))
                dialog.findChild(QDialogButtonBox).button(QDialogButtonBox.StandardButton.Save).click()
            QTimer.singleShot(0,assign_clearcasting)
            window.assign(7)
            assert window.slots[7].text()=="Clearcasting"
            window.slots[7].click()
            assert host.auras[16870]
            host.p.layerControls.spells.gears[1].Click(host.p.layerControls.spells.gears[1])
            window.refresh()
            assert window.runtime.interface()[2]>1220
            if snapshot:
                window.grab().save(snapshot)
            print("Scene",window.last_result,window.render_error,flush=True)
            window.host.p.SelectTab("library")
            window.refresh()
            def find_row(predicate):
                return next(i for i,row in window.rows.items() if predicate(row))
            search=find_row(lambda row: row["kind"]=="EditBox" and row["rect"][2]>250)
            window.input(search,"edit","166602")
            host.p.rows[1].Click(host.p.rows[1])
            window.refresh()
            until(lambda: window.last_result.get("models",0)==1 and window.last_result.get("drawn")==1)
            def model_has_pixels():
                return js("(()=>{const gl=getContext('webgl2'),b=new Uint8Array(canvas.width*canvas.height*4);gl.readPixels(0,0,canvas.width,canvas.height,gl.RGBA,gl.UNSIGNED_BYTE,b);for(let i=4;i<b.length;i+=4){if(Math.abs(b[i]-b[0])+Math.abs(b[i+1]-b[1])+Math.abs(b[i+2]-b[2])>24)return true;}return false;})()")
            until(model_has_pixels)
            assert not window.last_result.get("error"), window.last_result
            print("166602",window.last_result,js("inspect()"),flush=True)
            window.input(find_row(lambda r:r["text"]=="Add effect layer"),"click")
            assert host.p.tab=="config"
            window.input(find_row(lambda r:r.get("save")),"click")
            saved=json.loads(window.path.read_text(encoding="utf-8"))
            assert saved["bakes"]["DRUID:restoration"]["effects"][-1]["fileID"]==166602
            restored=Runtime(assets,saved["bakes"])
            assert json.loads(restored.host.export())["effects"][-1]["fileID"]==166602
            window.runtime.E.OpenAuthoringClassMenu(host.p.authorClass)
            classes=unpacked(host.menu())
            assert len(classes)==9
            host.choose(next(i for i,c in enumerate(classes,1) if c["text"]=="Mage"))
            window.refresh()
            assert host.key()==("MAGE","MAGE:arcane")
            assert any(r.get("file","").startswith("MageRebootArcane") for r in window.runtime.scene(.01)["rows"])
            assert window.slots[0].text()=="Arcane Blast"
            assert window.slots[7].text()=="+"
            stage=host.p.crestPreview.frame
            config=host.p.crestPreview.config
            window.mode_button.click()
            assert window.view.size()==window.surface.size()
            window.status.setText("Game view with the action bar visible")
            app.processEvents()
            assert window.view.size()==window.centralWidget().size()
            rows=window.runtime.scene(0,1920,1080)["rows"]
            art=next(r for r in rows if r.get("file","").startswith("MageRebootArcane"))
            _,_,cx,cy=window.runtime.E.GetCapGeometry(config,config.flip)
            x,w=art["rect"][0],art["rect"][2]
            assert abs((x+w/2)*1920-(960+(config.x-cx)*host.ppu))<.001
            assert abs(w*1920-324*config.size/100*host.ppu)<.001
            # Project off-origin actor points through the actual viewport shader
            # matrices and compare with the captured game camera in UI pixels.
            for model in (r for r in rows if r.get("model")):
                left,top,width,height=model["rect"]
                basis=model["basis"]
                fwd,right,up=basis[:3],basis[3:6],basis[6:9]
                point=[.2,-.1,.3]
                ray=[p*model["scale"]+o-e for p,o,e in zip(point,model["pos"],model["eye"])]
                depth=sum(a*b for a,b in zip(ray,fwd))
                if depth<=0:
                    continue
                factor=height*1080/(2*math.tan(model["fov"]/2)*depth)
                expected=[(left+width/2)*1920+factor*sum(a*b for a,b in zip(ray,right)),
                          (top+height/2)*1080-factor*sum(a*b for a,b in zip(ray,up))]
                matrices=js("camera("+json.dumps(model)+",1920/1080).values")
                def transform(matrix,vector):
                    return [sum(matrix[j*4+i]*v for j,v in enumerate(vector)) for i in range(4)]
                clip=transform(matrices[16:32],transform(matrices[:16],point+[1]))
                actual=[(1+clip[0]/clip[3])*960,(1-clip[1]/clip[3])*540]
                assert max(abs(a-b) for a,b in zip(actual,expected))<1e-6
            window.mode_button.click()
            assert not window.playfield
            # Check both targets in a resource bank as well as every spec picker.
            for i in range(1,len(classes)+1):
                window.runtime.E.OpenAuthoringClassMenu(host.p.authorClass)
                host.menu()
                host.choose(i)
                window.runtime.E.OpenCrestMenu(host.p.crest)
                specs=unpacked(host.menu())
                assert len(specs)==5
                for j,item in enumerate(specs,1):
                    window.runtime.E.OpenCrestMenu(host.p.crest)
                    host.menu()
                    host.choose(j)
                    window.refresh()
                    scene=window.runtime.scene(.01)
                    assert isinstance(scene["rows"],list)
                    assert window.slots[0].isEnabled()==("Resources" not in item["text"])
            print("Passed cast, buff, impact, scale, import/export and class switching.",flush=True)
        finally:
            if 'window' in locals():
                window.close()
            assets.close()

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--snapshot")
    check(parser.parse_args().snapshot)

