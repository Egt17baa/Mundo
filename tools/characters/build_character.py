"""Genera un personaje MPFB (rig game_engine sin dedos) + ropa + atlas unico -> GLB (malla LOD0 + LOD1, sin texturas).
Con --anims genera ademas la libreria de animaciones compartida (anims.glb) retargeteando el Quaternius UAL (CC0).

Uso:  blender -b --python build_character.py -- <perfil> <dir_salida> [--ual <glb>] [--anims]
Ver run_all.sh y README.md de esta carpeta.
"""
import bpy, sys, os, re, json, traceback
import numpy as np
from mathutils import Vector, Matrix, Quaternion

ARGS = sys.argv[sys.argv.index('--') + 1:]
PROFILE = ARGS[0]
OUT = ARGS[1]
UAL = ARGS[ARGS.index('--ual') + 1] if '--ual' in ARGS else ''
DO_ANIMS = '--anims' in ARGS
os.makedirs(OUT, exist_ok=True)

from bl_ext.user_default.mpfb.services.humanservice import HumanService

DATA = os.path.join(os.path.expanduser('~'), '.config/blender/4.2/extensions/.user/user_default/mpfb/data')
ATLAS = 1024

# ---------------------------------------------------------------- perfiles
# parts: (carpeta, ruta .mhclo, tris objetivo, tile px, tinte RGB opcional)
MALE = dict(proxy='male1591', gender=1.0)
FEMALE = dict(proxy='female1605', gender=0.0)

PROFILES = {
    'civil_m': dict(
        body=MALE, height=1.72,
        macro=dict(age=0.55, muscle=0.45, weight=0.42, proportions=0.5, height=0.5),
        race=dict(asian=0.1, caucasian=0.8, african=0.1),
        eyebrows='eyebrow004',
        variants=[  # (sufijo, piel, tinte del pelo, ojos)
            ('a', 'skins/toigo_light_skin_male_bronze/toigo_light_skin_male_bronze.mhmat', (0.20, 0.13, 0.08), 'brownlight'),
            ('b', 'skins/mindfront_skin_male_african_middleage/mindfront_skin_male_african_middleage.mhmat', (0.07, 0.06, 0.05), 'brown'),
        ],
        parts=[
            ('hair', 'short02/short02.mhclo', 900, 256, 'HAIR'),
            ('clothes', 'elvs_crude_t-shirt_male/elvs_crude_t-shirt_male.mhclo', 1000, 256, None, 1.0),
            ('clothes', 'toigo_wool_pants/toigo_wool_pants.mhclo', 800, 256, (1.7, 1.3, 0.9)),
        ]),
    'civil_f': dict(
        body=FEMALE, height=1.62,
        macro=dict(age=0.55, muscle=0.35, weight=0.45, proportions=0.5, height=0.5),
        race=dict(asian=0.1, caucasian=0.8, african=0.1),
        eyebrows='eyebrow001',
        variants=[
            ('a', 'skins/young_caucasian_female/young_caucasian_female.mhmat', (0.35, 0.2, 0.1), 'green'),
            ('b', 'skins/young_african_female/young_african_female.mhmat', (0.07, 0.05, 0.04), 'brown'),
        ],
        parts=[
            ('hair', 'ponytail01/ponytail01.mhclo', 1000, 256, 'HAIR'),
            ('clothes', 'joepal_crude_t-shirt_female/joepal_crude_t-shirt_female.mhclo', 800, 256, None, 1.0),
            ('clothes', 'toigo_long_full_skirt/toigo_long_full_skirt.mhclo', 900, 32, 'SOLID:0.52,0.36,0.24'),
        ]),
    'guerrero_antiguo': dict(
        body=MALE, height=1.78,
        macro=dict(age=0.57, muscle=0.75, weight=0.5, proportions=0.55, height=0.58),
        race=dict(asian=0.05, caucasian=0.9, african=0.05),
        eyebrows='eyebrow005',
        variants=[('a', 'skins/rehmanpolanski_skin_viking_tattoos/rehmanpolanski_skin_viking_tattoos.mhmat', (0.16, 0.1, 0.06), 'brown')],
        parts=[
            ('hair', 'short04/short04.mhclo', 800, 256, 'HAIR'),
            ('clothes', 'wdg_mycenaean_tunic/wdg_mycenaean_tunic.mhclo', 1000, 256, None, 1.0),
            ('clothes', 'rehmanpolanski_viking_pants/rehmanpolanski_viking_pants.mhclo', 600, 256, (1.5, 1.3, 1.0)),
            ('clothes', 'rehmanpolanski_viking_boots/rehmanpolanski_viking_boots.mhclo', 600, 256, (1.1, 0.9, 0.7)),
            ('clothes', 'rehmanpolanski_beard_viking/rehmanpolanski_beard_viking.mhclo', 450, 128, None),
        ]),
    'soldado_medieval': dict(
        body=MALE, height=1.78,
        macro=dict(age=0.58, muscle=0.65, weight=0.52, proportions=0.55, height=0.58),
        race=dict(asian=0.05, caucasian=0.9, african=0.05),
        eyebrows='eyebrow005',
        variants=[('a', 'skins/toigo_light_skin_male_freckles/toigo_light_skin_male_freckles.mhmat', (0.28, 0.2, 0.12), 'blue')],
        parts=[
            ('hair', 'short02/short02.mhclo', 600, 256, 'HAIR'),
            ('clothes', 'rehmanpolanski_viking_tunic/rehmanpolanski_viking_tunic.mhclo', 1300, 512, None, 1.0),
            ('clothes', 'rehmanpolanski_viking_pants/rehmanpolanski_viking_pants.mhclo', 700, 256, None),
            ('clothes', 'rehmanpolanski_viking_boots/rehmanpolanski_viking_boots.mhclo', 600, 256, None),
            ('clothes', 'rehmanpolanski_beard_viking/rehmanpolanski_beard_viking.mhclo', 400, 128, None),
            ('clothes', 'rehmanpolanski_moustache_viking/rehmanpolanski_moustache_viking.mhclo', 140, 64, None),
        ]),
    'soldado_moderno': dict(
        body=MALE, height=1.78,
        macro=dict(age=0.52, muscle=0.6, weight=0.5, proportions=0.5, height=0.55),
        race=dict(asian=0.05, caucasian=0.1, african=0.85),
        eyebrows='eyebrow002',
        variants=[('a', 'skins/mindfront_skin_male_african_middleage/mindfront_skin_male_african_middleage.mhmat', (0.06, 0.05, 0.04), 'brown')],
        parts=[
            ('hair', 'short01/short01.mhclo', 500, 128, 'HAIR'),
            ('clothes', 'namuhekam_male_polo_shirt/namuhekam_male_polo_shirt.mhclo', 1100, 256, None, 1.0),
            ('clothes', 'cortu_cargo_pants/cortu_cargo_pants.mhclo', 800, 256, (0.62, 0.68, 0.45)),
            ('clothes', 'toigo_ankle_boots_male/toigo_ankle_boots_male.mhclo', 700, 128, (0.3, 0.26, 0.2)),
        ]),
    'religioso': dict(
        body=MALE, height=1.74,
        macro=dict(age=0.62, muscle=0.35, weight=0.45, proportions=0.5, height=0.52),
        race=dict(asian=0.1, caucasian=0.8, african=0.1),
        eyebrows='eyebrow003',
        variants=[('a', 'skins/toigo_light_skin_male_bronze/toigo_light_skin_male_bronze.mhmat', (0.3, 0.3, 0.3), 'brownlight')],
        parts=[
            ('hair', 'short03/short03.mhclo', 600, 128, 'HAIR'),
            ('clothes', 'donitz_monk_robe/donitz_monk_robe.mhclo', 1900, 512, None, 0.75),
            ('clothes', 'wdg_scruffy_beard/wdg_scruffy_beard.mhclo', 350, 128, (0.5, 0.5, 0.5)),
        ]),
}
CFG = PROFILES[PROFILE]

# animaciones UAL -> nombre logico del juego (ver PREFS en scripts/view/characters/character_actor.gd)
# (nombre, accion base, accion de los brazos o None, modo): "sync" = brazos y cuerpo en bucle a la vez (el cuerpo se estira
# a la duracion de los brazos); "frozen" = brazos congelados en el primer fotograma (arma quieta mientras se anda o corre).
ANIMS = [
    ('idle', 'Idle_Loop_Rig', None, None), ('idle_arm', 'Idle_Loop_Rig', 'Sword_Idle_Rig', 'sync'),
    ('idle_gun', 'Idle_Loop_Rig', 'Pistol_Idle_Loop_Rig', 'sync'),
    ('walk', 'Walk_Loop_Rig', None, None), ('walk_arm', 'Walk_Loop_Rig', 'Sword_Idle_Rig', 'frozen'),
    ('walk_gun', 'Walk_Loop_Rig', 'Pistol_Idle_Loop_Rig', 'frozen'),
    ('run', 'Jog_Fwd_Loop_Rig', None, None), ('run_arm', 'Jog_Fwd_Loop_Rig', 'Sword_Idle_Rig', 'frozen'),
    ('run_gun', 'Jog_Fwd_Loop_Rig', 'Pistol_Idle_Loop_Rig', 'frozen'),
    ('melee', 'Sword_Attack_Rig', None, None), ('shoot', 'Pistol_Shoot_Rig', None, None),
    ('aim', 'Pistol_Aim_Neutral_Rig', None, None), ('thrust', 'Punch_Jab_Rig', None, None),
    ('cast', 'Spell_Simple_Shoot_Rig', None, None), ('punch', 'Punch_Cross_Rig', None, None),
    ('pick', 'PickUp_Table_Rig', None, None), ('death', 'Death01_Rig', None, None), ('hit', 'Hit_Chest_Rig', None, None),
]
ARM_BONES = set(['clavicle_l', 'upperarm_l', 'lowerarm_l', 'hand_l', 'clavicle_r', 'upperarm_r', 'lowerarm_r', 'hand_r'])


# ---------------------------------------------------------------- utilidades
def log(*a):
    print('MH>', *a, flush=True)


def deselect():
    for o in list(bpy.context.view_layer.objects):
        if o is not None:
            o.select_set(False)


def activate(o):
    deselect()
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def parse_kv(path):
    d = {}
    if not path or not os.path.isfile(path):
        return d
    for ln in open(path, encoding='utf-8', errors='ignore'):
        ln = ln.strip()
        if not ln or ln.startswith('#') or ln.startswith('//'):
            continue
        p = ln.split(None, 1)
        if len(p) == 2:
            d.setdefault(p[0], p[1].strip())
    return d


def mhmat_info(mhmat):
    """Devuelve (ruta textura difusa o None, color difuso)."""
    kv = parse_kv(mhmat)
    tex = kv.get('diffuseTexture')
    if tex:
        tex = os.path.normpath(os.path.join(os.path.dirname(mhmat), tex))
        if not os.path.isfile(tex):
            d = os.path.dirname(tex)
            for f in os.listdir(d):
                if f.lower() == os.path.basename(tex).lower():
                    tex = os.path.join(d, f)
                    break
            else:
                tex = None
    col = (0.8, 0.8, 0.8)
    if 'diffuseColor' in kv:
        try:
            col = tuple(float(x) for x in kv['diffuseColor'].split()[:3])
        except Exception:
            pass
    return tex, col


def mhclo_material(mhclo):
    kv = parse_kv(mhclo)
    m = kv.get('material')
    return os.path.normpath(os.path.join(os.path.dirname(mhclo), m)) if m else None


def tri_count(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# ---------------------------------------------------------------- 1. humano
def build_human():
    macro = dict(CFG['macro'])
    macro['gender'] = CFG['body']['gender']
    macro['cupsize'] = 0.5
    macro['firmness'] = 0.5
    macro['race'] = dict(CFG['race'])
    base = HumanService.create_human(mask_helpers=True, detailed_helpers=True, extra_vertex_groups=True, macro_detail_dict=macro)
    base.name = PROFILE + '_base'
    rig = HumanService.add_builtin_rig(base, 'game_engine', import_weights=True)
    rig.name = 'Armature'
    parts = []
    pn = CFG['body']['proxy']
    body = HumanService.add_mhclo_asset(os.path.join(DATA, 'proxymeshes/%s/%s.proxy' % (pn, pn)), base,
                                        asset_type='Proxymeshes', subdiv_levels=0, material_type='NONE')
    mask = base.modifiers.new('Hide base mesh', 'MASK')
    mask.vertex_group = 'body'
    mask.invert_vertex_group = True
    parts.append(dict(obj=body, kind='skin', tris=2400, tile=512, tint=None))
    eyes = HumanService.add_mhclo_asset(os.path.join(DATA, 'eyes/low-poly/low-poly.mhclo'), base, asset_type='Eyes',
                                        subdiv_levels=0, material_type='NONE')
    parts.append(dict(obj=eyes, kind='eyes', tris=200, tile=128, tint=None))
    eb = CFG['eyebrows']
    o = HumanService.add_mhclo_asset(os.path.join(DATA, 'eyebrows/%s/%s.mhclo' % (eb, eb)), base, asset_type='Eyebrows',
                                     subdiv_levels=0, material_type='NONE')
    parts.append(dict(obj=o, kind='hair', mhmat=os.path.join(DATA, 'eyebrows/%s/%s.mhmat' % (eb, eb)), tris=150, tile=64, tint='HAIR'))
    for sub, rel, tris, tile, tint, *rest in CFG['parts']:
        mh = os.path.join(DATA, sub, rel)
        o = HumanService.add_mhclo_asset(mh, base, asset_type='Hair' if sub == 'hair' else 'Clothes', subdiv_levels=0,
                                         material_type='NONE')
        parts.append(dict(obj=o, kind='hair' if sub == 'hair' else 'clothes', mhmat=mhclo_material(mh), tris=tris,
                          tile=tile, tint=tint, team=(rest[0] if rest else 0.0)))
    return base, rig, parts


# ---------------------------------------------------------------- 2. preparar partes
def prep_part(part, rig):
    o = part['obj']
    activate(o)
    if o.data.shape_keys:
        bpy.ops.object.shape_key_remove(all=True, apply_mix=True)
    for m in list(o.modifiers):
        if m.type == 'SUBSURF':
            o.modifiers.remove(m)
    for m in list(o.modifiers):
        if m.type == 'MASK':
            bpy.ops.object.modifier_apply(modifier=m.name)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    t = o.modifiers.new('tri', 'TRIANGULATE')
    bpy.ops.object.modifier_apply(modifier=t.name)
    cur = tri_count(o)
    tgt = part['tris']
    if cur > tgt:
        if cur > tgt * 2:
            w = o.modifiers.new('weld', 'WELD')
            w.merge_threshold = 0.0004
            bpy.ops.object.modifier_apply(modifier=w.name)
            cur = tri_count(o)
        for _ in range(4):
            if cur <= tgt * 1.05:
                break
            d = o.modifiers.new('dec', 'DECIMATE')
            d.decimate_type = 'COLLAPSE'
            d.ratio = max(0.02, tgt / cur)
            d.use_collapse_triangulate = True
            bpy.ops.object.modifier_apply(modifier=d.name)
            cur = tri_count(o)
    log('part', o.name, 'final', tri_count(o))
    bones = set(b.name for b in rig.data.bones)
    for vg in list(o.vertex_groups):
        if vg.name not in bones:
            o.vertex_groups.remove(vg)
    uvs = o.data.uv_layers
    while len(uvs) > 1:
        uvs.remove(uvs[len(uvs) - 1] if uvs[len(uvs) - 1] != uvs.active else uvs[0])
    o.data.materials.clear()


# ---------------------------------------------------------------- 3. atlas
def load_pixels(path, size):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    if (w, h) != (size, size):
        img.scale(size, size)
    arr = np.empty(size * size * 4, dtype=np.float32)
    img.pixels.foreach_get(arr)
    bpy.data.images.remove(img)
    return arr.reshape(size, size, 4)


def pack(items):
    order = sorted(items, key=lambda t: (-t[2], -t[1]))
    x = y = shelf = 0
    pos = {}
    for idx, w, h in order:
        if x + w > ATLAS:
            x = 0
            y += shelf
            shelf = 0
        if y + h > ATLAS:
            return None
        pos[idx] = (x, y)
        x += w
        shelf = max(shelf, h)
    return pos


def layout_atlas(parts):
    sizes = [p['tile'] for p in parts]
    while True:
        pos = pack([(i, s, s) for i, s in enumerate(sizes)])
        if pos is not None:
            break
        j = sizes.index(max(sizes))
        sizes[j] //= 2
    for i, p in enumerate(parts):
        p['tile_rect'] = (pos[i][0], pos[i][1], sizes[i])


def render_atlas(parts, name, skin_mhmat, eyes, hair_tint):
    """Pinta el atlas de una variante (piel, ojos y pelo distintos; la maqueta de tiles es la misma)."""
    atlas = np.zeros((ATLAS, ATLAS, 4), dtype=np.float32)
    atlas[...] = (0.5, 0.5, 0.5, 1.0)
    mask = np.zeros((ATLAS, ATLAS), dtype=np.float32)
    for p in parts:
        x, y, s = p['tile_rect']
        mh = p.get('mhmat')
        if p['kind'] == 'skin':
            mh = os.path.join(DATA, skin_mhmat)
        elif p['kind'] == 'eyes':
            mh = os.path.join(DATA, 'eyes/materials/%s.mhmat' % eyes)
        tex, col = mhmat_info(mh)
        if isinstance(p['tint'], str) and p['tint'].startswith('SOLID:'):
            tex = None   # color liso (las UV de esta prenda repiten la textura y se verian rayas)
            col = tuple(float(v) for v in p['tint'][6:].split(','))
        if tex:
            px = load_pixels(tex, s)
            if p['kind'] != 'hair':
                px[..., 3] = 1.0
        else:
            px = np.zeros((s, s, 4), dtype=np.float32)
            px[..., :3] = col
            px[..., 3] = 1.0
        if p.get('team', 0.0) > 0:
            # Prenda de equipo: se pasa a gris claro (conserva arrugas y sombreado) y el shader la tine con el color del equipo
            lum = px[..., 0] * 0.299 + px[..., 1] * 0.587 + px[..., 2] * 0.114
            norm = np.clip(lum / max(float(lum.mean()), 1e-3) * 0.78, 0.0, 1.0)
            px[..., 0] = px[..., 1] = px[..., 2] = norm
            mask[y:y + s, x:x + s] = p['team']
        tint = p['tint']
        if isinstance(tint, str) and tint.startswith('SOLID:'):
            tint = None
        if tint == 'HAIR':
            tint = hair_tint
        if tint:
            px[..., :3] = np.clip(px[..., :3] * np.array(tint, dtype=np.float32), 0, 1)
        atlas[y:y + s, x:x + s] = px
    img = bpy.data.images.new(name, ATLAS, ATLAS, alpha=True)
    img.pixels.foreach_set(atlas.reshape(-1))
    img.filepath_raw = os.path.join(OUT, name + '.png')
    img.file_format = 'PNG'
    img.save()
    mimg = bpy.data.images.new(name.rsplit('_', 1)[0] + '_mask', ATLAS, ATLAS, alpha=False)
    mimg.colorspace_settings.name = 'Non-Color'
    m4 = np.ones((ATLAS, ATLAS, 4), dtype=np.float32)
    m4[..., 0] = m4[..., 1] = m4[..., 2] = mask
    mimg.pixels.foreach_set(m4.reshape(-1))
    mimg.filepath_raw = os.path.join(OUT, name.rsplit('_', 1)[0] + '_mask.png')
    mimg.file_format = 'PNG'
    mimg.save()
    return img


def remap_uv(part):
    o = part['obj']
    x, y, s = part['tile_rect']
    uv = o.data.uv_layers.active.data
    arr = np.empty(len(uv) * 2, dtype=np.float32)
    uv.foreach_get('uv', arr)
    a = arr.reshape(-1, 2)
    f = a - np.floor(a)
    f[(f == 0) & (a > 0)] = 1.0
    inset = 1.5
    a2 = np.empty_like(a)
    a2[:, 0] = (x + inset + f[:, 0] * (s - 2 * inset)) / ATLAS
    a2[:, 1] = (y + inset + f[:, 1] * (s - 2 * inset)) / ATLAS
    uv.foreach_set('uv', a2.reshape(-1))


def make_material(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.7
    return mat


# ---------------------------------------------------------------- 4. esqueleto sin dedos
FINGER = re.compile(r'^(thumb|index|middle|ring|pinky)_\d\d_([lr])$')


def strip_fingers(rig, mesh):
    """Suma los pesos de los dedos a la mano y borra esos huesos (menos huesos = menos CPU de skinning)."""
    vgn = {vg.index: vg.name for vg in mesh.vertex_groups}
    moves = []
    for v in mesh.data.vertices:
        add = {'l': 0.0, 'r': 0.0}
        for g in v.groups:
            m = FINGER.match(vgn[g.group])
            if m:
                add[m.group(2)] += g.weight
        for s, w in add.items():
            if w > 0:
                moves.append((v.index, s, w))
    for vi, s, w in moves:
        mesh.vertex_groups['hand_' + s].add([vi], w, 'ADD')
    for vg in list(mesh.vertex_groups):
        if FINGER.match(vg.name):
            mesh.vertex_groups.remove(vg)
    activate(rig)
    bpy.ops.object.mode_set(mode='EDIT')
    for eb in list(rig.data.edit_bones):
        if FINGER.match(eb.name):
            rig.data.edit_bones.remove(eb)
    bpy.ops.object.mode_set(mode='OBJECT')


# ---------------------------------------------------------------- 5. retarget
SRC2TGT = {'DEF-hips': 'pelvis', 'DEF-spine.001': 'spine_01', 'DEF-spine.002': 'spine_02', 'DEF-spine.003': 'spine_03',
           'DEF-neck': 'neck_01', 'DEF-head': 'head'}
for s, sl in (('L', 'l'), ('R', 'r')):
    SRC2TGT.update({
        'DEF-shoulder.' + s: 'clavicle_' + sl, 'DEF-upper_arm.' + s: 'upperarm_' + sl,
        'DEF-forearm.' + s: 'lowerarm_' + sl, 'DEF-hand.' + s: 'hand_' + sl,
        'DEF-thigh.' + s: 'thigh_' + sl, 'DEF-shin.' + s: 'calf_' + sl, 'DEF-foot.' + s: 'foot_' + sl, 'DEF-toe.' + s: 'ball_' + sl,
    })
TGT2SRC = {v: k for k, v in SRC2TGT.items()}


def retarget(src, tgt):
    scn = bpy.context.scene
    scn.render.fps = 30
    sb = src.data.bones
    tb = tgt.data.bones
    s_rest = {b.name: b.matrix_local.copy() for b in sb}
    t_rest = {b.name: b.matrix_local.copy() for b in tb}

    def depth(b):
        d = 0
        while b.parent:
            b = b.parent
            d += 1
        return d
    order = sorted(tb, key=depth)
    hip_scale = t_rest['pelvis'].translation.z / s_rest['DEF-hips'].translation.z
    for pb in tgt.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    tgt.animation_data_create()
    src.animation_data_create()
    made = []
    def sample(act, frame):
        src.animation_data.action = act
        fi = int(frame)
        scn.frame_set(fi, subframe=frame - fi)
        return {n: pb.matrix.copy() for n, pb in src.pose.bones.items()}

    for newname, bname, aname, mode in ANIMS:
        base = bpy.data.actions.get(bname)
        arms = bpy.data.actions.get(aname) if aname else None
        if not base or (aname and not arms):
            log('falta accion', bname, aname)
            continue
        b0, b1 = int(base.frame_range[0]), int(round(base.frame_range[1]))
        if arms and mode == 'sync':
            a0, a1 = int(arms.frame_range[0]), int(round(arms.frame_range[1]))
            n_frames = a1 - a0
        else:
            n_frames = b1 - b0
            if arms:
                a0 = int(arms.frame_range[0])
        new = bpy.data.actions.new(newname)
        tgt.animation_data.action = new
        prev = {}
        for i in range(n_frames + 1):
            if arms and mode == 'sync':
                poses = sample(base, b0 + i * (b1 - b0) / float(n_frames))
                apose = sample(arms, a0 + i)
            else:
                poses = sample(base, b0 + i)
                apose = sample(arms, a0) if arms else None
            arm = {}
            for b in order:
                name = b.name
                base_m = t_rest[name] if not b.parent else arm[b.parent.name] @ t_rest[b.parent.name].inverted() @ t_rest[name]
                sname = TGT2SRC.get(name)
                if sname:
                    sp = (apose if (apose is not None and name in ARM_BONES) else poses)[sname]
                    D = sp.to_3x3() @ s_rest[sname].to_3x3().inverted()
                    R = D @ t_rest[name].to_3x3()
                    loc = base_m.translation.copy()
                    if name == 'pelvis':
                        delta = sp.translation - s_rest[sname].translation
                        loc = t_rest[name].translation + delta * hip_scale
                    M = Matrix.Translation(loc) @ R.to_4x4()
                else:
                    M = base_m
                arm[name] = M
                if b.parent:
                    basis = t_rest[name].inverted() @ t_rest[b.parent.name] @ arm[b.parent.name].inverted() @ M
                else:
                    basis = t_rest[name].inverted() @ M
                pb = tgt.pose.bones[name]
                q = basis.to_quaternion()
                if name in prev:
                    q.make_compatible(prev[name])
                prev[name] = q.copy()
                pb.rotation_quaternion = q
                pb.location = basis.translation
                fr = i + 1
                if sname:
                    pb.keyframe_insert('rotation_quaternion', frame=fr, group=name)
                    if name == 'pelvis':
                        pb.keyframe_insert('location', frame=fr, group=name)
        tgt.animation_data.action = None
        tr = tgt.animation_data.nla_tracks.new()
        tr.name = newname
        st = tr.strips.new(newname, 1, new)
        st.name = newname
        made.append(newname)
    src.animation_data.action = None
    for pb in tgt.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    return made


# ---------------------------------------------------------------- main
def export(rig, objs, path, anims):
    deselect()
    for o in objs:
        o.hide_viewport = False
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True,
                              export_animations=anims, export_animation_mode='NLA_TRACKS',
                              export_skins=True, export_image_format='NONE', export_yup=True,
                              export_apply=False, export_force_sampling=True,
                              export_optimize_animation_size=True, export_anim_single_armature=True,
                              export_morph=False, export_cameras=False, export_lights=False)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base, rig, parts = build_human()
    body = parts[0]['obj']
    zs = [(body.matrix_world @ v.co).z for v in body.data.vertices]
    scale_f = CFG['height'] / (max(zs) - min(zs))
    for p in parts:
        prep_part(p, rig)
    layout_atlas(parts)
    for p in parts:
        remap_uv(p)
    activate(base)
    bpy.ops.object.delete()
    deselect()
    for p in parts:
        p['obj'].select_set(True)
        p['obj'].parent = None
    bpy.context.view_layer.objects.active = parts[0]['obj']
    bpy.ops.object.join()
    mesh = bpy.context.view_layer.objects.active
    mesh.name = PROFILE
    mesh.data.name = PROFILE
    mesh.data.materials.clear()
    mesh.data.materials.append(make_material(PROFILE + '_mat'))
    mesh.parent = rig
    mesh.matrix_parent_inverse = rig.matrix_world.inverted()
    for m in list(mesh.modifiers):
        mesh.modifiers.remove(m)
    am = mesh.modifiers.new('Armature', 'ARMATURE')
    am.object = rig
    strip_fingers(rig, mesh)
    rig.scale = (scale_f, scale_f, scale_f)
    deselect()
    rig.select_set(True)
    mesh.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    activate(mesh)
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    mesh.data.polygons.foreach_set('use_smooth', [True] * len(mesh.data.polygons))
    log('LOD0 tris', tri_count(mesh), 'verts', len(mesh.data.vertices))
    # LOD1
    lod = mesh.copy()
    lod.data = mesh.data.copy()
    lod.name = PROFILE + '_lod1'
    lod.data.name = PROFILE + '_lod1'
    bpy.context.collection.objects.link(lod)
    activate(lod)
    for m in list(lod.modifiers):
        if m.type != 'ARMATURE':
            lod.modifiers.remove(m)
    d = lod.modifiers.new('dec', 'DECIMATE')
    d.ratio = min(1.0, 1800.0 / tri_count(mesh))
    d.use_collapse_triangulate = True
    bpy.ops.object.modifier_move_to_index(modifier='dec', index=0)
    bpy.ops.object.modifier_apply(modifier='dec')
    log('LOD1 tris', tri_count(lod))
    # atlas (una variante por entrada)
    for suffix, skin, hair, eyes in CFG['variants']:
        render_atlas(parts, '%s_%s' % (PROFILE, suffix), skin, eyes, hair)
    export(rig, [rig, mesh, lod], os.path.join(OUT, PROFILE + '.glb'), False)
    json.dump(dict(profile=PROFILE, lod0_tris=tri_count(mesh), lod1_tris=tri_count(lod),
                   bones=[b.name for b in rig.data.bones]), open(os.path.join(OUT, PROFILE + '_info.json'), 'w'), indent=1)
    if DO_ANIMS and UAL:
        before = set(bpy.data.objects.keys())
        bpy.ops.import_scene.gltf(filepath=UAL)
        new = [bpy.data.objects[n] for n in bpy.data.objects.keys() if n not in before]
        src = [o for o in new if o.type == 'ARMATURE'][0]
        made = retarget(src, rig)
        for o in new:
            bpy.data.objects.remove(o, do_unlink=True)
        mesh.hide_viewport = True
        lod.hide_viewport = True
        export(rig, [rig], os.path.join(OUT, 'anims.glb'), True)
        log('anims', made)
    log('DONE')


try:
    main()
except Exception:
    traceback.print_exc()
    sys.exit(1)
