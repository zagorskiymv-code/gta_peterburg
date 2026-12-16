"""Reconcile OSM sites with the already compressed blocks of the playable city."""
from math import cos, sin
from shapely.geometry import LineString, Point, box
from historic_sites import outline


# Surveyed OSM blocks (west to east); see docs/petersburg1899/center-1899.md.
# Addresses here are modern lot locators, not evidence for the 1899 roofline.
FRONTS = [
    (-167.2, -461, '1027334', 'Дом Общества страхования от огня', 4),
    (-122.1, -448, '419768', 'Дом Чаплиных', 4),
    (-93.5, -433.9, '1028087', 'Строгановский дворец', 3),
    (-71, -436.2, '1268114', 'Дом наследников Мертенса', 4),
    (-41.1, -467.7, '102305449', 'Дом О. К. Жуковской', 4),
    (9.5, -454.7, '7034614', 'Дом Энгельгардта', 4),
    (33.9, -450.3, '2873195', 'Дом страхового общества «Россия»', 5),
    (55.3, -453, '60203061', 'Пассаж', 3),
    (79.3, -447.5, '16655507', 'Дом Г. Г. Елисеева', 5),
    (121.4, -391.9, '1588865', 'Дворец Белосельских-Белозерских', 3),
]

SADOVAYA = [(74.29, -480.45), (61.45, -424.88)]
SQUARE = box(12.8, -511, 24.7, -476.2)


def fit_central_blocks(lots, courts, plazas, parks, paving, greens):
    # Redevelop only the parcels at the museum and Duma. Reserving them before
    # the parcel pass would re-roll unrelated building heights and yard types.
    duma = box(-2.5, -426, 4.5, -416)
    displaced = [lot for lot in lots if SQUARE.contains(Point(lot[:2])) or duma.contains(Point(lot[:2]))]
    assert len(displaced) == 4, ('surveyed replacement sites', displaced)
    for lot in displaced:
        lots.remove(lot)
    plazas.append(SQUARE)
    for x in (13.5, 20.25):
        for z in (-496, -487):
            parks.append(box(x, z, x+3.4, z+7))

    # Sadovaya crosses between the Passage and the future Eliseyev shop,
    # east (not west) of Gostiny Dvor. Keep both arches, the outer party
    # walls and the existing through route by the Fontanka.
    line = LineString(SADOVAYA)
    clearance = 3 + .15 + 1.65 + .2  # carriageway half-width, margin, footway, plinth
    affected = 0
    for lot in lots + courts:
        if outline(lot).distance(line) >= clearance:
            continue
        x, z, w, _, yaw = lot[:5]
        dx, dz = cos(yaw), -sin(yaw)
        if Point(x+dx, z+dz).distance(line) < Point(x-dx, z-dz).distance(line):
            dx, dz = -dx, -dz
        # The two back-street plots meet the prospect at a different angle.
        for step in range(1, int((w-6)*10)):
            trim = step/10
            lot[:3] = [x+dx*trim/2, z+dz*trim/2, w-trim]
            if outline(lot).distance(line) >= clearance:
                break
        else:
            raise ValueError(('undersized Sadovaya plot', x, z))
        assert len(lot) == 6 or lot[2] >= 18, ('yard too narrow', lot)
        affected += 1
    assert affected == 4, ('Sadovaya frontages', affected)
    patch = line.buffer(clearance).union(SQUARE)
    for layer in (greens, paving):
        for i, shape in enumerate(layer):
            if shape.intersects(patch):
                layer[i] = shape.difference(patch)
