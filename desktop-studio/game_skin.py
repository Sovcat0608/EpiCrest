"""Paint local Forever interface textures at device resolution with Qt."""
import io
import tempfile
from functools import lru_cache
from pathlib import Path

from PIL import Image, UnidentifiedImageError
from PySide6.QtCore import Qt, QRect
from PySide6.QtGui import QFontDatabase, QImage, QPixmap, QPainter, QColor, QPen
from PySide6.QtWidgets import QPushButton, QWidget


class GameSkin:
    def __init__(self, assets):
        self.assets = assets
        self.folder = tempfile.TemporaryDirectory(prefix="epicast-skin-")
        self.font = "Segoe UI"
        try:
            font_id = QFontDatabase.addApplicationFontFromData(assets.interface_asset(615960))
            families = QFontDatabase.applicationFontFamilies(font_id)
            if families:
                self.font = families[0]
        except OSError:
            pass
        self.buttons = ""
        urls = []
        for name, file_id in (("up",130828),("down",130825)):
            texture = self.texture(file_id)
            path = Path(self.folder.name, name + ".png")
            if not texture.isNull() and texture.save(str(path)):
                urls.append(path.as_posix())
        if len(urls) == 2:
            self.buttons = (f'QPushButton{{border-image:url("{urls[0]}") 5 9 5 9 stretch stretch;'
                            'border-width:4px 7px;color:#ffda68;padding:0;}'
                            f'QPushButton:pressed{{border-image:url("{urls[1]}") 5 9 5 9 stretch stretch;}}'
                            'QPushButton:hover{color:white} QPushButton:disabled{color:#87817c}')
        self.tabs={}
        for selected,file_id in ((False,136501),(True,136500)):
            path=Path(self.folder.name,f"tab-{file_id}.png")
            if self.texture(file_id).save(str(path)):
                color="#fff0af" if selected else "#e7cd82"
                self.tabs[selected]=(f'QPushButton{{background:#30281a;border-image:url("{path.as_posix()}") '
                                     f'6 10 2 10 stretch stretch;border-width:5px 7px 1px 7px;color:{color};padding:0;}}')
        self.checks=""
        base=self.texture(130755)
        mark=self.texture(130751)
        if not base.isNull() and not mark.isNull():
            unchecked=Path(self.folder.name,"unchecked.png")
            checked=Path(self.folder.name,"checked.png")
            base.save(str(unchecked))
            on=base.copy()
            painter=QPainter(on)
            painter.drawPixmap(on.rect(),mark)
            painter.end()
            on.save(str(checked))
            self.checks=(f'QCheckBox::indicator{{width:18px;height:18px;image:url("{unchecked.as_posix()}");}} '
                         f'QCheckBox::indicator:checked{{image:url("{checked.as_posix()}");}}')

    @lru_cache(maxsize=256)
    def texture(self, file_id):
        try:
            with Image.open(io.BytesIO(self.assets.interface_asset(file_id))) as source:
                img = source.convert("RGBA")
                if file_id in (130841,130874,130828,130825,136500,136501):
                    img = img.crop(img.getbbox())
                data = img.tobytes()
                return QPixmap.fromImage(QImage(data,img.width,img.height,img.width*4,QImage.Format.Format_RGBA8888).copy())
        except (OSError, ValueError, NotImplementedError, UnidentifiedImageError):
            return QPixmap()


class SpellSlot(QPushButton):
    def __init__(self, index, skin):
        super().__init__()
        self.skin = skin
        self.number = str(index + 1)
        self.image = QPixmap()
        self.setFixedSize(46,46)
        self.setCursor(Qt.CursorShape.PointingHandCursor)

    def paintEvent(self, event):
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        box = self.rect().adjusted(3,3,-3,-3)
        p.fillRect(box,QColor("#201c1d"))
        if self.image.isNull():
            p.setPen(QColor("#978568"))
            p.drawText(box,Qt.AlignmentFlag.AlignCenter,"+" if self.text()=="+" else self.text()[:2])
        else:
            p.drawPixmap(box,self.image)
        rim = self.skin.texture(130841)
        if not rim.isNull():
            p.drawPixmap(self.rect(),rim)
        p.setPen(QColor("#fff7d4"))
        p.drawText(box.adjusted(3,1,-2,0),Qt.AlignmentFlag.AlignTop|Qt.AlignmentFlag.AlignRight,self.number)
        if self.underMouse() or self.hasFocus() or self.isDown():
            p.setPen(QPen(QColor("#eed077"),2))
            p.drawRect(self.rect().adjusted(2,2,-3,-3))


class CastBar(QWidget):
    def __init__(self, parent, skin):
        super().__init__(parent)
        self.skin = skin
        self.state = None
        self.setAttribute(Qt.WidgetAttribute.WA_TransparentForMouseEvents)
        self.hide()

    def display(self, state, icon, bottom):
        self.state = state
        if not state:
            self.hide()
            return
        self.icon = icon
        parent = self.parentWidget()
        width = min(310, parent.width()-12)
        self.setGeometry((parent.width()-width)//2, max(0,parent.height()-bottom-36),width,36)
        self.show()
        self.raise_()
        self.update()

    def paintEvent(self, event):
        if not self.state:
            return
        p = QPainter(self)
        p.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform)
        channel = self.state["mode"] == "channel"
        total, elapsed = self.state["duration"], self.state["elapsed"]
        ratio = min(1,max(0,elapsed/max(.001,total)))
        frame = self.rect().adjusted(32,0,0,0)
        bar = frame.adjusted(12,10,-12,-9)
        p.fillRect(bar,QColor("#1d1811"))
        filled = QRect(bar)
        filled.setWidth(round(bar.width()*((1-ratio) if channel else ratio)))
        p.fillRect(filled,QColor("#367d65" if channel else "#a8731a"))
        shine = self.skin.texture(137012)
        p.setOpacity(.35)
        p.drawPixmap(filled,shine)
        p.setOpacity(1)
        p.drawPixmap(frame,self.skin.texture(130874))
        p.drawPixmap(QRect(1,4,28,28),self.icon)
        p.drawPixmap(QRect(0,3,30,30),self.skin.texture(130841))
        p.setPen(Qt.GlobalColor.white)
        p.drawText(bar.adjusted(4,0,-3,0),Qt.AlignmentFlag.AlignVCenter,self.state["name"])
        p.drawText(bar.adjusted(0,0,-4,0),Qt.AlignmentFlag.AlignVCenter|Qt.AlignmentFlag.AlignRight,f"{max(0,total-elapsed):.1f}s")

