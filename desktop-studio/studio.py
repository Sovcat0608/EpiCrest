"""Native desktop controls for the Epicast FrameXML studio."""
import json
import math
import sys
import time
from pathlib import Path
from PySide6.QtCore import Qt, QEvent, QTimer, QUrl, QSaveFile, QIODevice, QStandardPaths, QLockFile
from PySide6.QtGui import QColor, QFont, QAction, QPixmap
from PySide6.QtWidgets import (QApplication, QMainWindow, QWidget, QVBoxLayout, QHBoxLayout,
    QPushButton, QLabel, QLineEdit, QCheckBox, QSlider, QMenu, QDialog, QFormLayout,
    QComboBox, QDoubleSpinBox, QSpinBox, QDialogButtonBox, QMessageBox, QFrame, QSpacerItem, QSizePolicy)
from PySide6.QtWebEngineCore import QWebEnginePage, QWebEngineProfile, QWebEngineUrlRequestInterceptor
from PySide6.QtWebEngineWidgets import QWebEngineView
from runtime import Assets, Runtime, ROOT, unpacked
from spells import BOOK
from game_skin import GameSkin, CastBar, SpellSlot


class LocalOnly(QWebEngineUrlRequestInterceptor):
    def __init__(self, port, parent):
        super().__init__(parent)
        self.port = port

    def interceptRequest(self, request):
        url = request.requestUrl()
        if not (url.scheme() == "http" and url.host() == "127.0.0.1" and url.port() == self.port):
            if url.scheme() not in ("blob", "data", "about"):
                request.block(True)


class ViewPage(QWebEnginePage):
    def javaScriptConsoleMessage(self, level, text, line, source):
        if level == QWebEnginePage.JavaScriptConsoleMessageLevel.ErrorMessageLevel:
            self.parent().render_error = text


def rgb(values):
    return QColor.fromRgbF(*values[:3]).name()


class Studio(QMainWindow):
    def __init__(self, assets, folder):
        super().__init__()
        self.assets = assets
        self.skin = GameSkin(assets)
        self.pending_cast = None
        folder.mkdir(parents=True, exist_ok=True)
        self.lock = QLockFile(str(folder / "session.lock"))
        if not self.lock.tryLock(0):
            raise RuntimeError("This desktop Studio session is already open.")
        self.path = folder / "studio.json"
        self.session = json.loads(self.path.read_text(encoding="utf-8")) if self.path.exists() else {}
        previous_layout = ROOT / "prototypes/renderer/.cache/game-config.json"
        layout = json.loads(previous_layout.read_text(encoding="utf-8")) if previous_layout.exists() else {}
        cached_scale=(layout.get("pixelsPerUnit") or {}).get("y")
        if isinstance(cached_scale,(int,float)) and cached_scale>0:
            self.session.setdefault("pixelsPerUnit",cached_scale)
        placements=layout.get("crests",{})
        for key, fields in self.session.get("placements",{}).items():
            placements.setdefault(key,{}).update(fields)
        self.runtime = Runtime(assets, self.session.get("bakes", {}), placements)
        self.layout_date = layout.get("savedAt","")[:10]
        self.playfield = False
        self.host = self.runtime.host
        for rows in BOOK.values():
            for spell, name, _, _ in rows:
                self.host.spells[spell] = name
        self.controls = {}
        self.last_key = None
        self.frame_pending = False
        self.loaded = False
        self.render_error = ""
        self.last_result = {}
        self.layout_scale = None
        self.setWindowTitle("Epicast · Forever Desktop Studio")
        self.resize(1370, 920)
        self.setMinimumSize(900, 650)
        root = QWidget()
        self.setCentralWidget(root)
        layout = QVBoxLayout(root)
        layout.setContentsMargins(8, 4, 8, 6)
        layout.setSpacing(5)
        self.surface = QWidget()
        self.playfield_spacer=QSpacerItem(1,1,QSizePolicy.Policy.Minimum,QSizePolicy.Policy.Expanding)
        layout.addWidget(self.surface, 1)
        self.surface.setStyleSheet("background:#101018;")
        self.view = QWebEngineView(self.surface)
        self.cast_bar = CastBar(self.view,self.skin)
        self.profile = QWebEngineProfile(self)
        self.guard = LocalOnly(QUrl(assets.url).port(), self.profile)
        self.profile.setUrlRequestInterceptor(self.guard)
        self.page = ViewPage(self.profile, self)
        self.view.setPage(self.page)
        self.meter = QLabel(self.view)
        self.meter.setAlignment(Qt.AlignmentFlag.AlignCenter)
        self.meter.setStyleSheet("background:transparent;color:white;")
        self.meter.hide()
        self.view.setContextMenuPolicy(Qt.ContextMenuPolicy.NoContextMenu)
        self.view.loadFinished.connect(self.on_load)
        self.view.renderProcessTerminated.connect(lambda *_: self.report("Graphics process stopped. Reopen the Studio to restart it."))
        self.view.setUrl(QUrl(assets.url+"/desktop/viewport.html"))
        bar = QHBoxLayout()
        layout.addLayout(bar)
        bar.addStretch()
        self.bar_label = QLabel("Action bar")
        bar.addWidget(self.bar_label)
        self.slots = []
        for index in range(8):
            btn = SpellSlot(index,self.skin)
            btn.clicked.connect(lambda _, i=index: self.activate(i))
            btn.setContextMenuPolicy(Qt.ContextMenuPolicy.CustomContextMenu)
            btn.customContextMenuRequested.connect(lambda _, i=index: self.assign(i))
            bar.addWidget(btn)
            self.slots.append(btn)
        stop = QPushButton("Interrupt")
        stop.clicked.connect(self.interrupt)
        bar.addWidget(stop)
        calibrate = QPushButton("Game scale…")
        calibrate.clicked.connect(self.calibrate)
        bar.addWidget(calibrate)
        self.mode_button=QPushButton("Game view")
        self.mode_button.setCheckable(True)
        self.mode_button.toggled.connect(self.change_view)
        bar.addWidget(self.mode_button)
        bar.addStretch()
        for button in (stop, calibrate, self.mode_button):
            if self.skin.buttons:
                button.setStyleSheet(self.skin.buttons)
            button.setMinimumHeight(25)
        fullscreen=QAction(self)
        fullscreen.setShortcut("F11")
        fullscreen.triggered.connect(lambda: self.showNormal() if self.isFullScreen() else self.showFullScreen())
        self.addAction(fullscreen)
        self.status = QLabel()
        layout.addWidget(self.status)
        self.notice = ""
        self.last_tick = time.monotonic()
        self.timer = QTimer(self)
        self.timer.setTimerType(Qt.TimerType.PreciseTimer)
        self.timer.timeout.connect(self.tick)
        self.timer.start(16)
        self.refresh()

    def persist(self):
        file = QSaveFile(str(self.path))
        if not file.open(QIODevice.OpenModeFlag.WriteOnly):
            raise OSError(file.errorString())
        data = json.dumps(self.session, ensure_ascii=False, indent=2).encode("utf-8")
        if file.write(data) != len(data) or not file.commit():
            raise OSError(file.errorString())

    def on_load(self, success):
        self.loaded = success
        if not success:
            self.report("The local graphics surface could not load.")

    def report(self, text):
        self.notice = text
        self.status.setText(text)

    def closeEvent(self, event):
        self.timer.stop()
        self.loaded = False
        self.host.cancelCast()
        self.lock.unlock()
        super().closeEvent(event)

    def resizeEvent(self, event):
        super().resizeEvent(event)
        if hasattr(self, "controls") and hasattr(self, "status"):
            QTimer.singleShot(0, self.refresh)

    def make_control(self, row):
        key, kind = row["id"], row["kind"]
        if kind in ("Button","CheckButton"):
            widget = QCheckBox(self.surface) if kind == "CheckButton" else QPushButton(self.surface)
            widget.clicked.connect(lambda _, i=key: self.input(i, "click"))
        elif kind == "EditBox":
            widget = QLineEdit(self.surface)
            widget.textEdited.connect(lambda v, i=key: self.input(i, "edit", v))
            widget.returnPressed.connect(lambda i=key: self.input(i, "commit"))
            widget.editingFinished.connect(lambda i=key: self.input(i, "blur"))
        elif kind == "Slider":
            widget = QSlider(Qt.Orientation.Horizontal, self.surface)
            widget.valueChanged.connect(lambda v, i=key: self.input(i, "slider", v))
        else:
            widget = QLabel(self.surface)
            widget.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        self.controls[key] = widget
        widget.setProperty("studioRow",key)
        widget.installEventFilter(self)
        return widget

    def eventFilter(self, watched, event):
        key=watched.property("studioRow")
        if key and event.type()==QEvent.Type.Wheel:
            steps=int(event.angleDelta().y()/120)
            if steps and self.host.wheel(key,steps,bool(event.modifiers() & Qt.KeyboardModifier.ShiftModifier)):
                self.refresh()
                return True
        if isinstance(watched,QLineEdit) and event.type()==QEvent.Type.KeyPress and event.key()==Qt.Key.Key_Escape:
            self.input(key,"escape")
            watched.clearFocus()
            return True
        return super().eventFilter(watched,event)

    def refresh(self):
        rows, stage, width, height = self.runtime.interface()
        scale = min(self.surface.width()/width, self.surface.height()/height)
        if scale <= 0:
            return
        physical = scale * self.devicePixelRatioF()
        screen=self.screen().size()
        calibration = (physical, self.session.get("pixelsPerUnit",1.0),
                       screen.height()*self.devicePixelRatioF(),screen.width()*self.devicePixelRatioF())
        if self.layout_scale != calibration:
            self.layout_scale = calibration
            self.host.calibrate(*calibration)
        x0 = round((self.surface.width()-width*scale)/2)
        y0 = round((self.surface.height()-height*scale)/2)
        def place(widget, rect):
            x,y,w,h = rect[:4]
            widget.setGeometry(x0+round(x*scale),y0+round(y*scale),max(1,round((x+w)*scale)-round(x*scale)),
                               max(1,round((y+h)*scale)-round(y*scale)))
        self.rows = {r["id"]:r for r in rows}
        for key,widget in self.controls.items():
            if key not in self.rows:
                widget.hide()
        for row in rows:
            key,kind = row["id"],row["kind"]
            widget = self.controls.get(key) or self.make_control(row)
            place(widget,row["rect"])
            widget.blockSignals(True)
            widget.setEnabled(row["enabled"])
            if kind == "Slider":
                widget.setRange(int(row.get("lo",0)),int(row.get("hi",100)))
                widget.setValue(round(row.get("value",0)))
            elif kind == "EditBox":
                if widget.text()!=row["text"]:
                    widget.setText(row["text"])
            elif kind == "CheckButton":
                widget.setChecked(row.get("checked",False))
            else:
                label = row["text"]
                if row.get("gear"):
                    label = "⚙"
                if kind=="Button" and not label and row["rect"][2] <= 18:
                    label = "‹" if key%2 else "›"
                widget.setText(label.replace("responds to player spells","responds to the action bar"))
            widget.blockSignals(False)
            widget.setFont(QFont(self.skin.font, max(7,round(9*scale))))
            bg=row.get("bg"); border=row.get("border")
            if kind=="Frame":
                widget.setStyleSheet("background:"+rgb(bg or [.05,.05,.08])+";border:1px solid "+rgb(border or [.22,.23,.29])+";")
            elif kind=="FontString":
                widget.setWordWrap(True)
                widget.setAlignment(Qt.AlignmentFlag.AlignLeft|Qt.AlignmentFlag.AlignTop)
                widget.setStyleSheet("background:transparent;border:none;color:"+rgb(row.get("fg",[.83,.84,.87]))+";")
            elif kind=="Button":
                background=rgb(bg) if bg else "#66502b" if row.get("selected") else "qlineargradient(x1:0,y1:0,x2:0,y2:1,stop:0 #512c2d,stop:1 #281d25)"
                widget.setStyleSheet("QPushButton{background:"+background+";color:#f1dda3;border:1px solid "+(rgb(border) if border else "#685b49")+";border-radius:3px} QPushButton:hover{border-color:#e1c685} QPushButton:disabled{color:#a097a0}")
                if row.get("template")=="UIPanelButtonTemplate" and self.skin.buttons:
                    widget.setStyleSheet(self.skin.buttons)
                elif row.get("template")=="PanelTopTabButtonTemplate" and self.skin.tabs:
                    widget.setStyleSheet(self.skin.tabs.get(bool(row.get("selected")),""))
            elif kind=="CheckButton" and self.skin.checks:
                widget.setStyleSheet(self.skin.checks)
            widget.show()
            widget.raise_()
        if self.playfield:
            for widget in self.controls.values():
                widget.hide()
            self.surface.setGeometry(self.centralWidget().rect())
            self.surface.lower()
            self.view.setGeometry(self.surface.rect())
        else:
            place(self.view,stage)
        self.view.raise_()
        cl,key = self.host.key()
        if key != self.last_key:
            self.host.clearSignals()
            self.pending_cast = None
            self.last_key = key
            self.notice = ""
        self.bar_label.setText(cl.title())
        for i,btn in enumerate(self.slots):
            item=self.bar_items()[i]
            btn.setText(item[1] if item else "+")
            btn.image = self.spell_icon(item[0]) if item else QPixmap()
            btn.setAccessibleName(item[1] if item else f"Assign spell to slot {i+1}")
            btn.update()
            btn.setToolTip((item[1]+" · click to simulate; right-click to edit") if item else "Assign a spell")
            btn.setEnabled(not key.startswith("RESOURCE"))
        if not self.notice:
            layout_info="   ·   Layout snapshot "+self.layout_date if self.layout_date else "   ·   Addon layout defaults"
            if "pixelsPerUnit" not in self.session:
                layout_info+="   ·   Game scale unmeasured"
            self.status.setText("Forever "+self.assets.build+"   ·   "+key+"   ·   1 game UI unit = "+format(calibration[1],".3g")+" physical px"+layout_info)

    def input(self,key,event,value=None):
        row=self.rows.get(key,{})
        if row.get("close") and event=="click":
            self.close()
            return
        if row.get("export") and event=="click":
            if self.runtime.E.FlushStudioInputs():
                QApplication.clipboard().setText(self.host.export())
                self.report("Crest bake copied to the clipboard.")
            return
        self.host.input(key,event,value)
        menu=unpacked(self.host.menu())
        if menu:
            widget=self.controls[key]
            popup=QMenu(self)
            for i,item in enumerate(menu,1):
                action=popup.addAction(item["text"])
                action.setCheckable(True)
                action.setChecked(item["checked"])
                action.triggered.connect(lambda _,n=i:self.menu_choice(n))
            popup.exec(widget.mapToGlobal(widget.rect().bottomLeft()))
        if row.get("save") and event=="click":
            for k,v in self.host.saved().items():
                self.session.setdefault("bakes",{})[k]=json.loads(v)
            self.persist()
            self.report("Desktop session saved.")
        self.refresh()

    def menu_choice(self,index):
        self.host.choose(index)
        self.refresh()

    def bar_items(self):
        cl,key=self.host.key()
        bars=self.session.setdefault("bars",{})
        if key not in bars:
            starters=[self.client_defaults(item) for item in BOOK.get(cl,[])[:3]]
            bars[key]=starters+[None]*(8-len(starters))
        return bars[key]

    def spell_icon(self, spell_id):
        icon=self.assets.spell(spell_id).get("icon")
        image=self.skin.texture(icon or 134400)
        return self.skin.texture(134400) if image.isNull() else image

    def client_defaults(self, item):
        item=list(item)
        data=self.assets.spell(item[0])
        milliseconds=data.get("castMs" if item[2]=="cast" else "durationMs",0)
        if item[2]!="instant" and milliseconds>0:
            item[3]=milliseconds/1000
        return item

    def interrupt(self):
        self.pending_cast=None
        self.host.cancelCast()
        self.report("Cast interrupted.")

    def change_view(self, enabled):
        self.playfield=enabled
        layout=self.centralWidget().layout()
        if not enabled:
            layout.removeItem(self.playfield_spacer)
            layout.insertWidget(0,self.surface,1)
            layout.activate()
        if enabled:
            # The simulated UIParent extends behind both bars. Qt must not
            # shrink the playfield on a later layout pass during a cast.
            layout.removeWidget(self.surface)
            layout.insertSpacerItem(0,self.playfield_spacer)
            layout.setStretch(0,1)
            layout.activate()
            self.host.p.SelectTab("config")
            self.host.p.previewActualSize=True
            self.host.p.previewZoom=1
            self.host.p.layerControls.noLayer=True
            self.host.p.layerControls.selectedID=None
            self.host.p.RefreshTarget()
        self.mode_button.setText("Back to Studio" if enabled else "Game view")
        self.notice=""
        self.refresh()

    def activate(self,index):
        item=self.bar_items()[index]
        if not item:
            self.assign(index)
            return
        if self.host.p.tab!="config":
            self.host.p.SelectTab("config")
            self.refresh()
            self.last_result={}
        if not (self.last_result.get("castReady") and self.last_result.get("bank","").startswith(self.last_key+":")):
            self.pending_cast=(self.last_key,list(item),time.monotonic())
            self.report("Loading crest effects for "+item[1]+"…")
            return
        self.start_cast(item)

    def start_cast(self,item):
        self.host.trigger(*item)
        self.report(item[1]+" · "+item[2]+(" · "+str(item[3])+" s" if item[3] else ""))

    def assign(self,index):
        cl,key=self.host.key()
        if key.startswith("RESOURCE"):
            return
        item=self.bar_items()[index]
        dialog=QDialog(self)
        dialog.setWindowTitle("Assign action-bar spell")
        form=QFormLayout(dialog)
        picker=QComboBox();picker.addItem("Custom spell",None)
        choices=[self.client_defaults(item) for item in BOOK.get(cl,[])]
        for spell in self.host.waiting().values():
            text=str(spell.spell)
            if not any(str(v[0])==text or v[1].lower()==text.lower() for v in choices):
                record=self.assets.spell(text)
                choices.append(self.client_defaults((record.get("id",int(text) if text.isdigit() else 0),
                    record.get("name") or text,"instant" if record.get("castMs")==0 else "cast",2)))
        for v in choices:
            picker.addItem(v[1],v)
        name=QLineEdit();spell_id=QSpinBox();spell_id.setRange(0,2147483647);spell_id.setSpecialValueText("Match by name")
        mode=QComboBox()
        for label,id_ in [("Cast → success","cast"),("Channel → success","channel"),("Instant success","instant"),("Buff active","buff"),("Proc glow","proc")]:
            mode.addItem(label,id_)
        duration=QDoubleSpinBox();duration.setRange(.05,120);duration.setValue(2);duration.setSuffix(" s")
        cadence=QDoubleSpinBox();cadence.setRange(0,120);cadence.setValue(1)
        cadence.setSuffix(" s");cadence.setSpecialValueText("Off");cadence.setEnabled(False)
        for label,field in [("Class spell",picker),("Spell name",name),("Spell ID",spell_id),("Signal",mode),("Duration",duration),("Channel tick interval",cadence)]:
            form.addRow(label,field)
        def fill(v):
            if v:
                spell_id.setValue(max(0,v[0]));name.setText(v[1]);mode.setCurrentIndex(mode.findData(v[2]));duration.setValue(max(.05,v[3]))
                cadence.setValue(v[4] if len(v)>4 else 1)
        picker.currentIndexChanged.connect(lambda _:fill(picker.currentData()))
        def lookup():
            data=self.assets.spell(spell_id.value())
            if data.get("name"):
                name.setText(data["name"])
                seconds=data.get("castMs",0)/1000
                if seconds>0:
                    mode.setCurrentIndex(mode.findData("cast"))
                    duration.setValue(seconds)
        spell_id.editingFinished.connect(lookup)
        mode.currentIndexChanged.connect(lambda _:duration.setEnabled(mode.currentData()!="instant"))
        mode.currentIndexChanged.connect(lambda _:cadence.setEnabled(mode.currentData()=="channel"))
        fill(item)
        buttons=QDialogButtonBox(QDialogButtonBox.StandardButton.Save|QDialogButtonBox.StandardButton.Cancel)
        clear=buttons.addButton("Clear slot",QDialogButtonBox.ButtonRole.DestructiveRole)
        clear.clicked.connect(lambda:dialog.done(2))
        buttons.accepted.connect(lambda:dialog.accept() if name.text().strip() else name.setFocus())
        buttons.rejected.connect(dialog.reject);form.addRow(buttons)
        result=dialog.exec()
        if result:
            # A local negative ID routes name-only spell events without colliding with game IDs.
            from zlib import crc32
            display=name.text().strip()
            id_=spell_id.value() or self.assets.spell(display).get("id") or -(crc32(display.casefold().encode())+1)
            self.bar_items()[index]=None if result==2 else [id_,display,mode.currentData(),0 if mode.currentData()=="instant" else duration.value(),cadence.value()]
            self.persist();self.refresh()

    def calibrate(self):
        dialog=QDialog(self);dialog.setWindowTitle("Match game scale")
        form=QFormLayout(dialog)
        hint=QLabel("Open Artwork Config for this crest in WoW. Copy the command below into chat, run it, then paste the resulting chat draft here.")
        hint.setWordWrap(True)
        form.addRow(hint)
        command=QLineEdit('/run local e=EpicastEffectStudio.crestPreview local c=e.config local _,h=GetPhysicalScreenSize() ChatFrameUtil.OpenChat(strjoin(" ","ECscale",e.identity,h,UIParent:GetHeight(),c.size,c.x,c.y,c.flip and 1 or 0))')
        command.setReadOnly(True);form.addRow(command)
        px=QSpinBox();px.setRange(100,16384);px.setValue(round(self.screen().size().height()*self.devicePixelRatioF()))
        units=QDoubleSpinBox();units.setDecimals(3);units.setRange(100,32768);units.setValue(px.value()/self.session.get("pixelsPerUnit",1))
        form.addRow("Physical height (px)",px);form.addRow("UIParent height",units)
        target, _, _ = self.runtime.E.GetEffectLibraryTarget()
        def field(label,value,lo,hi):
            box=QDoubleSpinBox()
            box.setRange(lo,hi)
            box.setDecimals(3)
            box.setValue(value)
            form.addRow(label,box)
            return box
        size=field("Crest size (%)",target.size,self.runtime.E.crestSizeMin,self.runtime.E.crestSizeMax)
        horizontal=field("Horizontal from center",target.x,-8000,8000)
        vertical=field("Height from bottom",target.y,-2000,3000)
        mirror=QCheckBox("Mirror crest")
        mirror.setChecked(target.flip)
        form.addRow(mirror)
        capture=QLineEdit()
        capture.setPlaceholderText("ECscale …")
        form.addRow("WoW measurement",capture)
        feedback=QLabel()
        form.addRow(feedback)
        compare=QPushButton("Compare an effect with WoW…")
        compare.setEnabled(self.host.p.tab=="config")
        compare.clicked.connect(self.compare_effect)
        form.addRow(compare)
        buttons=QDialogButtonBox(QDialogButtonBox.StandardButton.Ok|QDialogButtonBox.StandardButton.Cancel)
        def load_measurement(text):
            ok=buttons.button(QDialogButtonBox.StandardButton.Ok)
            ok.setEnabled(not text.strip())
            feedback.clear()
            if not text.strip():
                return
            try:
                tag,identity,h,ui,pct,x,y,flip=text.split()
                if tag!="ECscale" or identity!=self.last_key or flip not in ("0","1"):
                    raise ValueError()
                fields=[(px,int(h)),(units,float(ui)),(size,float(pct)),(horizontal,float(x)),(vertical,float(y))]
                if not all(math.isfinite(v) and box.minimum()<=v<=box.maximum() for box,v in fields):
                    raise ValueError()
                for box,v in fields:
                    box.setValue(v)
                mirror.setChecked(flip=="1")
                feedback.setText("Loaded scale and placement for "+identity+".")
                ok.setEnabled(True)
            except (ValueError,OverflowError):
                feedback.setText("Paste a complete measurement from the same crest.")
        capture.textChanged.connect(load_measurement)
        buttons.accepted.connect(dialog.accept);buttons.rejected.connect(dialog.reject);form.addRow(buttons)
        dialog.resize(620,390)
        if dialog.exec():
            _,key=self.host.key()
            placement=dict(size=size.value(),x=horizontal.value(),y=vertical.value(),flip=mirror.isChecked())
            self.session.setdefault("placements",{})[key]=placement
            self.host.placeCrest(placement["size"],placement["x"],placement["y"],placement["flip"])
            self.session["pixelsPerUnit"]=px.value()/units.value();self.persist()
            self.host.p.previewActualSize=True;self.host.p.previewZoom=1
            self.notice="";self.refresh()

    def compare_effect(self):
        dialog=QDialog(self)
        dialog.setWindowTitle("Compare effect placement")
        form=QFormLayout(dialog)
        effects=QComboBox()
        for i,fx in self.host.p.crestPreview.addedEffectSlots.items():
            if self.host.registration(i):
                effects.addItem(f"{i} · {fx.libraryProfile.name} · {fx.libraryProfile.fileID}",i)
        form.addRow("Effect layer",effects)
        help_text=QLabel("Open Artwork Config on the same crest in WoW. Run this command, then copy the measurement from the chat input into this window. Compare motion-following layers at rest.")
        help_text.setWordWrap(True)
        form.addRow(help_text)
        command=QLineEdit()
        command.setReadOnly(True)
        paste=QLineEdit()
        result=QLabel()
        result.setWordWrap(True)
        def measure():
            index=effects.currentData()
            if not index:
                return
            # One command below WoW's 255-character limit. It opens an unsent draft.
            command.setText(f'/run local f=EpicastEffectStudio.crestPreview.addedEffectSlots[{index}] local s,a=f.nativeSmoke.slots[1].scene,f.art local x,y=s:GetCenter() ChatFrameUtil.OpenChat(strjoin(" ","EC1",f.libraryProfile.fileID,x-a:GetLeft(),a:GetTop()-y,s:GetWidth(),a:GetWidth()))')
            raw=paste.text().split()
            if not raw:
                result.setText("")
                return
            try:
                tag,file_id,gx,gy,gw,aw=raw
                model,dx,dy,dw,art=self.host.registration(index)
                if tag!="EC1" or int(file_id)!=model or float(aw)<=0:
                    raise ValueError()
                px=self.host.ppu
                # Compare at game size. Report physical width separately to catch a scale mismatch.
                deltas=[(d*art-float(v))*px for d,v in zip((dx,dy,dw),(gx,gy,gw))]
                result.setText("Desktop minus game at 1:1\nCenter X  %+.2f px     Center Y (down)  %+.2f px\nViewport width  %+.2f px     Artwork width  %+.2f px"%(*deltas,(art-float(aw))*px))
            except (ValueError,TypeError):
                result.setText("Paste the EC1 measurement for the selected effect.")
        effects.currentIndexChanged.connect(measure)
        paste.textChanged.connect(measure)
        measure()
        form.addRow("WoW command",command)
        form.addRow("Measurement",paste)
        form.addRow(result)
        dialog.resize(650,220)
        dialog.exec()

    def tick(self):
        if not self.loaded or self.frame_pending or self.isMinimized():
            return
        now=time.monotonic()
        ratio=self.view.devicePixelRatioF()
        viewport=(self.view.width()*ratio,self.view.height()*ratio) if self.playfield else ()
        scene=self.runtime.scene(min(.1,max(0,now-self.last_tick)),*viewport)
        cast=scene.get("cast")
        self.cast_bar.display(cast,self.spell_icon(cast["id"]) if cast else None,68 if self.playfield else 5)
        meter=scene.get("meter")
        self.meter.setVisible(bool(meter))
        if meter:
            x,y,w,h=meter["rect"]
            self.meter.setText(meter["text"])
            self.meter.setGeometry(round(x*self.view.width()),round(y*self.view.height())-21,round(w*self.view.width()),19)
        self.last_tick=now
        payload=json.dumps(scene,separators=(",",":"),allow_nan=False)
        script="JSON.stringify(window.desktopFrame ? desktopFrame("+payload+") : {ready:false})"
        self.frame_pending=True
        def done(value):
            self.frame_pending=False
            if not self.loaded:
                return
            if value:
                self.last_result=json.loads(value)
                if self.last_result.get("error"):self.report(self.last_result["error"])
                if self.pending_cast:
                    key,item,started=self.pending_cast
                    if self.last_result.get("castReady") and self.last_result.get("bank","").startswith(key+":"):
                        self.pending_cast=None
                        self.start_cast(item)
                    elif time.monotonic()-started>20:
                        self.pending_cast=None
                        self.report("Effect loading timed out for "+item[1]+". "+(self.last_result.get("error") or "Try the spell again."))
            elif self.render_error:
                self.report(self.render_error)
        self.page.runJavaScript(script,0,done)


def launch():
    app=QApplication(sys.argv)
    app.setApplicationName("Epicast Desktop Studio")
    app.setStyle("Fusion")
    app.setStyleSheet("QWidget{background:#11121a;color:#dedbe4} QLineEdit,QComboBox,QSpinBox,QDoubleSpinBox{background:#20202c;color:#faf5ff;border:1px solid #635a69;padding:2px} QPushButton{background:#302737;color:#efdca7;border:1px solid #655666;padding:3px} QMenu::item:selected{background:#51415c}")
    assets=None
    try:
        assets=Assets()
        location=QStandardPaths.writableLocation(QStandardPaths.StandardLocation.AppLocalDataLocation)
        window=Studio(assets,Path(location))
        window.show()
        return app.exec()
    except Exception as error:
        QMessageBox.critical(None,"Epicast Desktop Studio",str(error))
        return 1
    finally:
        if assets:assets.close()

if __name__=="__main__":
    sys.exit(launch())

