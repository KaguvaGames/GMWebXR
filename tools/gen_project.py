# Writes the demo project's .yy files, the extension's .yy and GMWebXR.yyp.
# Resources are made by hand (never gm-cli resourcetool). Re-run after adding a .gml event, a script or a JS function.
#     python tools/gen_project.py
#
# - Objects: every folder in objects/ with <Event>.gml files (names in EV below) becomes an object.
# - Scripts: every folder in scripts/ with <name>.gml.
# - Extension functions: every top-level `function __webxr_...(args)` in extensions/GMWebXR/GMWebXR.js, registered
#   hidden with a variable argument count (the GML wrappers in scripts/GMWebXR are the public API).
import os, re, sys, uuid

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
G = os.path.join(ROOT, "source", "GMWebXR_gml")
EXT = "GMWebXR"
VERSION = "1.0.0"

EV = {"Create_0": (0, 0), "Step_0": (3, 0), "Step_1": (3, 1), "Step_2": (3, 2), "Draw_0": (8, 0),
      "Draw_64": (8, 64), "Draw_72": (8, 72), "Draw_73": (8, 73), "Draw_75": (8, 75), "Draw_76": (8, 76),
      "Draw_77": (8, 77), "Other_3": (7, 3), "Other_4": (7, 4), "Other_5": (7, 5), "CleanUp_0": (12, 0), "Other_60": (7, 60), "Other_72": (7, 72),
      "Destroy_0": (1, 0)}

# room -> (objects, width, height). The first room is the start room.
# XR rooms clear nothing themselves: the extension clears the XR framebuffer (alpha 0 in AR, so the world shows).
ROOMS = [
    ("rm_xr_menu", ["obj_xr_menu"], 1280, 720),
    ("rm_xr_vr", ["obj_xr_vr"], 1280, 720),
    ("rm_xr_ar", ["obj_xr_ar"], 1280, 720),
    ("rm_xr_tests", ["obj_xr_tests"], 1280, 720),
]
XR_ROOMS = {"rm_xr_vr", "rm_xr_ar", "rm_xr_tests"}
PERSISTENT = {"obj_xr_loader"}
# while the demo is being written, keep only the rooms whose objects exist
ROOMS = [r for r in ROOMS if all(os.path.isdir(os.path.join(G, "objects", o)) for o in r[1])]


def w(path, txt):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", newline="\n").write(txt)


def gen_objects():
    names = []
    d0 = os.path.join(G, "objects")
    for o in sorted(os.listdir(d0)) if os.path.isdir(d0) else []:
        d = os.path.join(d0, o)
        evs = []
        for f in sorted(os.listdir(d)):
            if not f.endswith(".gml"):
                continue
            t, n = EV[f[:-4]]
            evs.append('    {"$GMEvent":"v1","%%Name":"","collisionObjectId":null,"eventNum":%d,"eventType":%d,"isDnD":false,"name":"","resourceType":"GMEvent","resourceVersion":"2.0",},' % (n, t))
        w(os.path.join(d, o + ".yy"), '''{
  "$GMObject":"",
  "%%Name":"%s",
  "eventList":[
%s
  ],
  "managed":true,
  "name":"%s",
  "overriddenProperties":[],
  "parent":{"name":"Objects","path":"folders/Demo/Objects.yy",},
  "parentObjectId":null,
  "persistent":%s,
  "physicsAngularDamping":0.1,
  "physicsDensity":0.5,
  "physicsFriction":0.2,
  "physicsGroup":1,
  "physicsKinematic":false,
  "physicsLinearDamping":0.1,
  "physicsObject":false,
  "physicsRestitution":0.1,
  "physicsSensor":false,
  "physicsShape":1,
  "physicsShapePoints":[],
  "physicsStartAwake":true,
  "properties":[],
  "resourceType":"GMObject",
  "resourceVersion":"2.0",
  "solid":false,
  "spriteId":null,
  "spriteMaskId":null,
  "visible":true,
}''' % (o, "\n".join(evs), o, "true" if o in PERSISTENT else "false"))
        names.append(o)
    return names


NL = "\n"
BG = '''    {"$GMRBackgroundLayer":"","%Name":"Background","animationFPS":30.0,"animationSpeedType":0,"colour":4281409071,"depth":100,"effectEnabled":true,"effectType":null,"gridX":32,"gridY":32,"hierarchyFrozen":false,"hspeed":0.0,"htiled":false,"inheritLayerDepth":false,"inheritLayerSettings":false,"inheritSubLayers":true,"inheritVisibility":true,"layers":[],"name":"Background","properties":[],"resourceType":"GMRBackgroundLayer","resourceVersion":"2.0","spriteId":null,"stretch":false,"userdefinedAnimFPS":false,"userdefinedDepth":false,"visible":true,"vspeed":0.0,"vtiled":false,"x":0,"y":0,},'''


def gen_rooms():
    view = '    {"hborder":32,"hport":720,"hspeed":-1,"hview":720,"inherit":false,"objectId":null,"vborder":32,"visible":false,"vspeed":-1,"wport":1280,"wview":1280,"xport":0,"xview":0,"yport":0,"yview":0,},'
    for r, insts, rw, rh in ROOMS:
        d = os.path.join(G, "rooms", r)
        tag = r.upper().replace("RM_", "")
        names = ["inst_%s_%d" % (tag, i) for i in range(len(insts))]
        order = NL.join('    {"name":"%s","path":"rooms/%s/%s.yy",},' % (n, r, r) for n in names)
        il = NL.join('        {"$GMRInstance":"v4","%%Name":"%s","colour":4294967295,"frozen":false,"hasCreationCode":false,"ignore":false,"imageIndex":0,"imageSpeed":1.0,"inheritCode":false,"inheritedItemId":null,"inheritItemSettings":false,"isDnd":false,"name":"%s","objectId":{"name":"%s","path":"objects/%s/%s.yy",},"properties":[],"resourceType":"GMRInstance","resourceVersion":"2.0","rotation":0.0,"scaleX":1.0,"scaleY":1.0,"x":0.0,"y":0.0,},' % (n, n, o, o, o) for n, o in zip(names, insts))
        xr = r in XR_ROOMS
        w(os.path.join(d, r + ".yy"), '''{
  "$GMRoom":"v1",
  "%%Name":"%s",
  "creationCodeFile":"",
  "inheritCode":false,
  "inheritCreationOrder":false,
  "inheritLayers":false,
  "instanceCreationOrder":[
%s
  ],
  "isDnd":false,
  "layers":[
    {"$GMRInstanceLayer":"","%%Name":"Instances","depth":0,"effectEnabled":true,"effectType":null,"gridX":32,"gridY":32,"hierarchyFrozen":false,"inheritLayerDepth":false,"inheritLayerSettings":false,"inheritSubLayers":true,"inheritVisibility":true,"instances":[
%s
      ],"layers":[],"name":"Instances","properties":[],"resourceType":"GMRInstanceLayer","resourceVersion":"2.0","userdefinedDepth":false,"visible":true,},
%s
  ],
  "name":"%s",
  "parent":{"name":"Rooms","path":"folders/Demo/Rooms.yy",},
  "parentRoom":null,
  "physicsSettings":{"inheritPhysicsSettings":false,"PhysicsWorld":false,"PhysicsWorldGravityX":0.0,"PhysicsWorldGravityY":10.0,"PhysicsWorldPixToMetres":0.1,},
  "resourceType":"GMRoom",
  "resourceVersion":"2.0",
  "roomSettings":{"Height":%d,"inheritRoomSettings":false,"persistent":false,"Width":%d,},
  "sequenceId":null,
  "views":[
%s
  ],
  "viewSettings":{"clearDisplayBuffer":%s,"clearViewBackground":false,"enableViews":false,"inheritViewSettings":false,},
  "volume":1.0,
}''' % (r, order, il, "" if xr else BG, r, rh, rw, NL.join([view] * 8), "false" if xr else "true"))


def gen_scripts():
    names = []
    d0 = os.path.join(G, "scripts")
    for s in sorted(os.listdir(d0)):
        folder = "GMWebXR" if s.startswith("GMWebXR") else "Demo/Scripts"
        fname = "GMWebXR" if folder == "GMWebXR" else "Scripts"
        w(os.path.join(d0, s, s + ".yy"), '''{
  "$GMScript":"v1",
  "%%Name":"%s",
  "isCompatibility":false,
  "isDnD":false,
  "name":"%s",
  "parent":{"name":"%s","path":"folders/%s.yy",},
  "resourceType":"GMScript",
  "resourceVersion":"2.0",
}''' % (s, s, fname, folder))
        names.append(s)
    return names


def gen_extension():
    js = open(os.path.join(G, "extensions", EXT, EXT + ".js"), encoding="utf8").read()
    funcs = re.findall(r"^function (__webxr_\w+)\s*\(([^)]*)\)", js, re.M)
    fl = []
    for name, args in funcs:
        fl.append('''        {"$GMExtensionFunction":"","%%Name":"%s","argCount":-1,"args":[],"documentation":"","externalName":"%s","help":"","hidden":true,"kind":5,"name":"%s","resourceType":"GMExtensionFunction","resourceVersion":"2.0","returnType":2,},''' % (name, name, name))
    w(os.path.join(G, "extensions", EXT, EXT + ".yy"), '''{
  "$GMExtension":"",
  "%%Name":"%s",
  "androidactivityinject":"",
  "androidclassname":"",
  "androidcodeinjection":"",
  "androidinject":"",
  "androidmanifestinject":"",
  "androidPermissions":[],
  "androidProps":false,
  "androidsourcedir":"",
  "author":"",
  "classname":"",
  "copyToTargets":32,
  "description":"WebXR (immersive VR and AR) for GameMaker HTML5 games",
  "exportToGame":true,
  "extensionVersion":"%s",
  "files":[
    {"$GMExtensionFile":"v1","%%Name":"","constants":[],"copyToTargets":32,"filename":"%s.js","final":"","functions":[
%s
      ],"init":"","kind":5,"name":"","origname":"","ProxyFiles":[],"resourceType":"GMExtensionFile","resourceVersion":"2.0","uncompress":false,"usesRunnerInterface":false,},
  ],
  "gradleinject":"",
  "hasConvertedCodeInjection":true,
  "helpfile":"",
  "HTML5CodeInjection":"",
  "html5Props":false,
  "IncludedResources":[],
  "installdir":"",
  "iosCocoaPodDependencies":"",
  "iosCocoaPods":"",
  "ioscodeinjection":"",
  "iosdelegatename":"",
  "iosplistinject":"",
  "iosProps":false,
  "iosSystemFrameworkEntries":[],
  "iosThirdPartyFrameworkEntries":[],
  "license":"MIT",
  "maccompilerflags":"",
  "maclinkerflags":"",
  "macsourcedir":"",
  "name":"%s",
  "options":[],
  "optionsFile":"options.json",
  "packageId":"",
  "parent":{"name":"GMWebXR","path":"folders/GMWebXR.yy",},
  "productId":"",
  "resourceType":"GMExtension",
  "resourceVersion":"2.0",
  "sourcedir":"",
  "supportedTargets":-1,
  "tvosclassname":"",
  "tvosCocoaPodDependencies":"",
  "tvosCocoaPods":"",
  "tvoscodeinjection":"",
  "tvosdelegatename":"",
  "tvosmaccompilerflags":"",
  "tvosmaclinkerflags":"",
  "tvosplistinject":"",
  "tvosProps":false,
  "tvosSystemFrameworkEntries":[],
  "tvosThirdPartyFrameworkEntries":[],
}''' % (EXT, VERSION, EXT, "\n".join(fl), EXT))
    return len(funcs)


def gen_shaders():
    names = sorted(os.listdir(os.path.join(G, "shaders")))
    for s in names:
        w(os.path.join(G, "shaders", s, s + ".yy"), '''{
  "$GMShader":"",
  "%%Name":"%s",
  "name":"%s",
  "parent":{"name":"Scripts","path":"folders/Demo/Scripts.yy",},
  "resourceType":"GMShader",
  "resourceVersion":"2.0",
  "type":1,
}''' % (s, s))
    return names


def gen_yyp(objs, scripts):
    res = ['    {"id":{"name":"%s","path":"extensions/%s/%s.yy",},},' % (EXT, EXT, EXT)]
    res += ['    {"id":{"name":"%s","path":"scripts/%s/%s.yy",},},' % (s, s, s) for s in scripts]
    res += ['    {"id":{"name":"%s","path":"shaders/%s/%s.yy",},},' % (s, s, s) for s in gen_shaders()]
    inc = [(f, os.path.relpath(b, G).replace("\\", "/")) for b, _d, fs in os.walk(os.path.join(G, "datafiles")) for f in sorted(fs)]
    inc = "\n".join('    {"$GMIncludedFile":"","%%Name":"%s","CopyToMask":-1,"filePath":"%s","name":"%s","resourceType":"GMIncludedFile","resourceVersion":"2.0",},' % (f, p, f) for f, p in inc)
    res += ['    {"id":{"name":"%s","path":"objects/%s/%s.yy",},},' % (o, o, o) for o in objs]
    res += ['    {"id":{"name":"%s","path":"rooms/%s/%s.yy",},},' % (r[0], r[0], r[0]) for r in ROOMS]
    order = "\n".join('    {"roomId":{"name":"%s","path":"rooms/%s/%s.yy",},},' % (r[0], r[0], r[0]) for r in ROOMS)
    folders = [("GMWebXR", "folders/GMWebXR.yy"), ("Demo", "folders/Demo.yy"), ("Objects", "folders/Demo/Objects.yy"),
               ("Rooms", "folders/Demo/Rooms.yy"), ("Scripts", "folders/Demo/Scripts.yy")]
    fl = "\n".join('    {"$GMFolder":"","%%Name":"%s","folderPath":"%s","name":"%s","resourceType":"GMFolder","resourceVersion":"2.0",},' % (n, p, n) for n, p in folders)
    w(os.path.join(G, "GMWebXR.yyp"), '''{
  "$GMProject":"v1",
  "%%Name":"GMWebXR",
  "AudioGroups":[
    {"$GMAudioGroup":"v1","%%Name":"audiogroup_default","exportDir":"","name":"audiogroup_default","resourceType":"GMAudioGroup","resourceVersion":"2.0","targets":-1,},
  ],
  "configs":{"children":[{"children":[],"name":"Autotest",},],"name":"Default",},
  "defaultScriptType":0,
  "Folders":[
%s
  ],
  "ForcedPrefabProjectReferences":[],
  "IncludedFiles":[
%s
  ],
  "isEcma":false,
  "LibraryEmitters":[],
  "MetaData":{"IDEVersion":"2024.14.4.222",},
  "name":"GMWebXR",
  "resources":[
%s
  ],
  "resourceType":"GMProject",
  "resourceVersion":"2.0",
  "RoomOrderNodes":[
%s
  ],
  "templateType":"game",
  "TextureGroups":[
    {"$GMTextureGroup":"","%%Name":"Default","autocrop":true,"border":2,"compressFormat":"bz2","customOptions":"","directory":"","groupParent":null,"isScaled":true,"loadType":"default","mipsToGenerate":0,"name":"Default","resourceType":"GMTextureGroup","resourceVersion":"2.0","targets":-1,},
  ],
}''' % (fl, inc, "\n".join(res), order))


objs = gen_objects()
gen_rooms()
scripts = gen_scripts()
n = gen_extension()
gen_yyp(objs, scripts)
print("objects %d, scripts %d, rooms %d, extension functions %d" % (len(objs), len(scripts), len(ROOMS), n))
