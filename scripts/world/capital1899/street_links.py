"""Second survey on the compressed capital, not the separate metric map.

Adjust *after* initial parcel subdivision. Redrawing a river before that
step would reseed hundreds of unrelated house styles and courtyard layouts.
See docs/petersburg1899/street-links-1899.md for evidence and compromises.
"""
from math import cos, sin, dist
from shapely.geometry import LineString, Polygon, box
from shapely.ops import unary_union
from historic_sites import outline

# Sadovaya runs from the Engineers' Castle, via the existing transverse
# street, past the Passage and east side of Gostiny Dvor, then to Sennaya.
SADOVAYA_NORTH = [(60,-517.82),(74.29,-480.45)]
SADOVAYA_SOUTH = [(61.45,-424.88),(55.65,-407),(50.5,-383),(37.9,-375.2)]
SENNAYA = [(-26,-345),(-32,-339),(-69,-332.8)]
MARKET = Polygon([(-70,-343),(-61,-350),(-35,-341),(-33,-336),(-68,-329)])
STALL_Z = [-349,-345.6,-342.2]
GOSTINY = [30,-399.38,34,21]
# One shared street: First Line (west) and Cadet Line (east).
CADET = [(-415.14,-638),(-430,-673.8),(-438,-681.7),(-458.35,-684.732)]

# The former straight road crossed the Fontanka *below* the Moika source.
# From the castle one must first cross the Moika on the Engineers' Bridge,
# change direction at the Summer Garden, then cross the Fontanka.
GARDEN_LINK = [(46.5,-558.45),(46.5,-588),(85,-579.35),(93.4,-559)]
PANTELEIMONOVSKAYA = [GARDEN_LINK[-1],(191,-559)]
LINKS = [(6,SADOVAYA_NORTH),(6,SADOVAYA_SOUTH),(6,SENNAYA),
         (7.5,CADET),(6,GARDEN_LINK),(9,PANTELEIMONOVSKAYA)]


def bend_fontanka(channels):
    # The market belongs on Spassky Island. Keep the 22 m width, upstream
    # crossings, mouth and attachments of the old southern district.
    width, river = channels[-1]
    assert width == 22 and river[-3] == (-96,-325)
    return channels[:-1] + [(width,river[:-3]+[(-28,-323),(-60,-317),(-96,-315.6)]+river[-2:])]


def survey(roads,lots,courts,plazas,greens,paving,strip):
    def at(layer,x,z):
        item, = [l for l in layer if dist(l[:2],(x,z))<.01]
        return item

    # These four ordinary street houses remain on the same blocks. Refit
    # to the new street and quay without losing their storeys or identities.
    at(lots,97.013,-570.98)[:4] = [99.95,-570.2,6.8,8.5]
    at(lots,89.113,-581.3)[:4] = [94,-582.6,10.656,7.8]
    at(lots,-447.523,-677.904)[:5] = [-446.5,-672.5,15.2,5.1,2.994]
    at(lots,-418.357,-644.696)[:5] = [-418.5,-670,7.5,6.1,-1.177]
    # Keep the *west* party wall and the full four-wing courtyard.
    court = at(courts,56.942,-495.93)
    x,z,w,_,yaw = court[:5]
    shift = (20.5-w)/2
    court[:3] = [x+cos(yaw)*shift,z-sin(yaw)*shift,20.5]
    court.append(w)  # Original span for shop sign selection / stable RNG.
    assert outline(court).distance(LineString(SADOVAYA_NORTH)) > 5
    assert roads[13][1][1] == (58,-559)
    roads[13] = (9,roads[13][1][:2])
    roads.extend(LINKS)
    plazas.remove(box(-82,-335,-31,-302))
    plazas.append(MARKET)
    patch = unary_union([strip(path,w+4) for w,path in LINKS]+[MARKET])
    for layer in (greens,paving):
        for i, shape in enumerate(layer):
            if shape.intersects(patch):
                layer[i] = shape.difference(patch)


def garden_spans(land):
    """Measure the two distinct river crossings, not their dry approaches."""
    spans = []
    for a,b in zip(GARDEN_LINK,GARDEN_LINK[1:3]):
        wet = LineString([a,b]).difference(land)
        assert wet.geom_type == "LineString" and wet.length > 10
        spans.append([*wet.coords[0],*wet.coords[-1]])
    return spans


def street_names(roads):
    """The named parts of old and new axes; gameplay road IDs stay stable."""
    def axis(i):
        return LineString(roads[i][1])

    # The alignment changes once beyond Gostiny Dvor: the playable map
    # already has three short connectors; avoid superimposing extra roads.
    liteiny_end = axis(18).intersection(axis(0)).coords[0]
    crossing = axis(17).intersection(axis(24)).coords[0]
    middle = [roads[23][1][3],roads[23][1][2],crossing]
    sadovaya = SADOVAYA_NORTH + roads[71][1][1:] + SADOVAYA_SOUTH[1:] + middle + SENNAYA
    return [
        ["Садовая улица",4.8,sadovaya],
        ["Галерная улица",4.2,roads[59][1]],
        ["Конногвардейский бульвар",4.8,roads[57][1]],
        ["Ново-Исакиевская улица",4.2,roads[58][1]],
        ["Почтамтская улица",5.5,[roads[6][1][1],*roads[5][1][:2]]],
        ["Малая Морская улица",5.5,[*roads[5][1][2:4],(-218,-362.333)]],
        ["Дворцовая набережная",5.2,[*roads[14][1][:2],(-52,-636.08)]],
        ["1-я линия В.О.",5.75,roads[40][1]+CADET[1:],"Кадетская линия В.О."],
        ["Прачечный мост",5.8,[(50.05,-646.22),(61,-647),(72.05,-645.67)]],
        ["Симеоновский мост",5.8,[(85.04,-518.97),(109.1,-520.43)]],
        ["Пантелеймоновская улица",6.3,[(85,-579.35),(93.4,-559),(136,-559)]],
        ["Симеоновская улица",5.8,[(109.1,-520.43),(135,-522)]],
        ["Гагаринская набережная",5.8,[(72.05,-645.67),(136,-638)]],
        ["Литейный проспект",6.8,roads[18][1][:3]+[liteiny_end]],
        ["Владимирский проспект",6.8,[liteiny_end,(139,-361)]],
        ["Знаменская улица",5.8,roads[19][1]],
        ["Верхний Лебяжий мост",5.6,[(15.5,-643.57),(19,-644),(22.5,-644.25)]],
        ["Думская улица",4,[(14,-436),(3,-393)]],
        ["Михайловская улица",4,[(14,-436),(25,-469.65)]],
    ]
