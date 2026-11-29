"""Build the Restoration/Arcane beta from the verified .34 Studio package family."""
import hashlib
from pathlib import Path
import re
import sys
from zipfile import ZipFile, ZIP_DEFLATED, ZIP_STORED

BUILD = "0.1.0-beta.19"
SOURCE = "0.1.0-beta.18.segments.34"
NAMES = ("Epicast", "Epicast_Druid", "Epicast_Mage")
SPECS = {"DRUID:restoration","MAGE:arcane","RESOURCE:left","RESOURCE:right"}

def scope_bake(raw):
    # The Studio emitter produces one table per line with quoted crest keys.
    def tables(match):
        entries = re.split(rb'(?:^|,)(\["[A-Z]+:[A-Za-z0-9]+"\]=)',match[2])
        if entries[0] or len(entries)<3:
            raise ValueError("Unrecognized Studio bake layout")
        return match[1]+b'{'+b','.join(k+v for k,v in zip(entries[1::2],entries[2::2])
                         if k[2:-3].decode() in SPECS)+b'}'
    out,n=re.subn(rb'(?m)^(E\.(?:CrestBakes|CustomEffectBakes)=)\{([^\r\n]*)\}(?=\r?$)',tables,raw)
    if n!=2 or not all(b'["'+s.encode()+b'"]' in out for s in SPECS):
        raise ValueError("Missing release bake entries")
    return out

def select(name,path,shared):
    if path.startswith("StudioCrests/"):
        label=path.split("/")[1].split("-v")[0]
        return label in ("DruidRestoration","Arcane") or path in shared
    if path.startswith("Media/"):
        return path.startswith(("Media/EpicastIcon.","Media/DruidRestoration","Media/Restoration","Media/MageRebootArcane"))
    return True

def prepare(source, out):
    out.mkdir(parents=True,exist_ok=True)
    with ZipFile(source/"Epicast_Druid.zip") as d:
        plan=d.read("Epicast_Druid/StudioRestorationWarmup.lua")
        shared={p.decode().replace("\\\\","/") for p in re.findall(rb'StudioCrests\\\\DruidBalance-[A-Za-z0-9-]+\\\\StudioDruidBalanceSize\d+Page\d+\.png',plan)}
        assert len(shared)==3 and all("Epicast_Druid/"+p in d.namelist() for p in shared)
        seal_data=next(n for n in d.namelist() if n.endswith("/StudioDruidBalanceData.lua"))
        seal_folder=seal_data.split("/",1)[1].rsplit("/",1)[0]
        shared.update(seal_folder+"/"+page.decode() for page in set(re.findall(rb'"(StudioDruidBalanceSize\d+Page\d+\.png)"',d.read(seal_data))))
        shared.update(seal_folder+"/"+file for file in ("StudioDruidBalance.lua","StudioDruidBalanceData.lua"))
        assert all("Epicast_Druid/"+p in d.namelist() and not p.endswith("Page0.png") for p in shared)
    for name in NAMES:
        with ZipFile(source/(name+".zip")) as src, ZipFile(out/(name+"-"+BUILD+".zip"),"w",compression=ZIP_DEFLATED,compresslevel=6) as dst:
            for item in src.infolist():
                prefix,path=item.filename.split("/",1)
                assert prefix==name and ".." not in Path(path).parts
                if not select(name,path,shared): continue
                data=src.read(item)
                if path in (name+".toc","ClassPackBootstrap.lua","ClassPack.lua"):
                    assert SOURCE.encode() in data
                    data=data.replace(SOURCE.encode(),BUILD.encode())
                if path.endswith("/StudioDruidBalance.lua"):
                    start=data.index(b"    -- This pack carries the shared effect once.")
                    end=data.index(b"    for _,id in ipairs(ids) do",start)
                    data=data[:start]+data[end:]
                    start=data.index(b"local _, E = ...",data.index(b"return draw(target,crest,id,config)"))
                    data=data[:start]+data[data.index(b'end,"DRUID:DruidBalance",2)',start):]
                if path==name+".toc":
                    data=data.replace(b"# Epicast Studio Crest: DruidBalance",b"# Shared druid spell seal providers").replace(b"# End Epicast Studio Crest: DruidBalance",b"# End shared druid spell seal providers")
                    data=re.sub(rb'(?ms)^# Epicast Studio Crest: (DruidBalance|Frost)\r?\n.*?^# End Epicast Studio Crest: \1\r?\n',b'',data)
                    if name!="Epicast": assert b"## Dependencies: Epicast" in data
                if path=="ClassSpecs.lua":
                    marker=b'function E.CrestChoices(group,class)'
                    assert data.count(marker)==1
                    data=data.replace(marker,b'-- Restrict the public HUD and tester while preserving all saved class banks.\nlocal published = {DRUID={E.ClassSpecs.DRUID.slots[3]}, MAGE={E.ClassSpecs.MAGE.slots[3]}}\n'+marker)
                    needle=b'local definition=E.ClassSpecs[class or E.ActiveClass()];return definition and definition.slots or{}'
                    assert data.count(needle)==1
                    data=data.replace(needle,b'class=class or E.ActiveClass();local definition=E.ClassSpecs[class];return published[class] or (definition and definition.slots) or {}')
                    before=b'if definition and bank then for _,spec in ipairs(definition.slots)'
                    assert data.count(before)==1
                    data=data.replace(before,b'if definition and bank then for _,spec in ipairs(E.CrestChoices("spells",class))')
                if path=="CrestBakes.lua": data=scope_bake(data)
                if name=="Epicast" and path=="README.md":
                    data=(Path(__file__).with_name("release-notes.md")).read_bytes()
                if name=="Epicast" and path=="CHANGELOG.md":
                    data=b"# Beta 19 for WoW Forever\n\nCore and separate Restoration Druid and Arcane Mage packs. See README.md for installation.\n\n"+data
                dst.writestr(item.filename,data,compress_type=ZIP_STORED if path.endswith(".png") else ZIP_DEFLATED)
    (out/"SHA256SUMS.txt").write_text("".join(f"{hashlib.file_digest(f.open('rb'),'sha256').hexdigest()}  {f.name}\n" for f in sorted(out.glob("*.zip"))),encoding="ascii")

if __name__=="__main__":
    prepare(Path(sys.argv[1]),Path(sys.argv[2]))
