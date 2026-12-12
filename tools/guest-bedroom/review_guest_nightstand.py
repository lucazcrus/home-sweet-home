"""Refine the guest bedroom's existing oak nightstand for Blender review."""

from review import Item, linear_color, material, move_to, point
from review_woven import box, grain_shader


def build_guest_nightstand(target):
    item = Item("Criado-mudo de carvalho · hóspedes", {})
    oak = "guest_night_oak"
    recess = "guest_night_recess"
    grain_shader(item, oak, "Hóspedes · carvalho acetinado do criado-mudo",
                 [linear_color(tone) for tone in ("7D563A", "9A704A", "BE9369")], .46)
    item.m[recess] = material("Criado-mudo · madeira nas juntas recuadas", "65472E", .72)

    box(item, "Tampo de carvalho com cantos suavizados", (0, .467, 0), (.40, .026, .40), oak, .004)
    box(item, "Base encaixada da caixa", (0, .133, .006), (.370, .024, .356), oak, .0024)
    box(item, "Fundo em painel rebaixado", (0, .296, -.180), (.360, .326, .020), oak, .0022, "height")
    box(item, "Encontro interno atrás das frentes", (0, .294, .154), (.360, .315, .018), recess, .0014)
    for x, side in ((-.184, "esquerda"), (.184, "direita")):
        box(item, f"Lateral {side} com veio vertical", (x, .292, .005), (.026, .324, .381), oak, .003, "height")
        for z, end in ((.146, "dianteiro"), (-.146, "traseiro")):
            box(item, f"Pé {end} · {side}", (x * .87, .067, z), (.039, .134, .042), oak, .0035, "height")

    box(item, "Gaveta inferior · frente encaixada", (0, .217, .177), (.338, .139, .024), oak, .0030, "height")
    box(item, "Gaveta superior · frente encaixada", (0, .371, .177), (.338, .139, .024), oak, .0030, "height")
    box(item, "Travessa recuada na cava das gavetas", (0, .293, .168), (.338, .010, .015), oak, .0014)

    item.root.location = point(9.53, .055, 8.12)
    item.root["asset_id"] = "guest-night"
    item.root["envelope_m"] = [.40, .40, .48]
    for obj in (item.root, *item.root.children_recursive):
        move_to(obj, target)
    return item.root
