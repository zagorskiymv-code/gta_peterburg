"""North and east of the parish, on the oblique Peski grid (Strunsky, 1897)."""
from shapely.geometry import Polygon
from mainland_extension import offset, parcel, route
from peski_extension import point, THIRD
from parish_extension import (GREEK_NORTH, SLON_NORTH, DEGTYARNAYA,
                              FOURTH_EAST, FIFTH, SIXTH_EAST, SEVENTH)

REGION = "Мытнинская часть Песков"
PATCH = Polygon([point(u,v) for u,v in [
    (94,15),(124,9),(172,12),(178,65),(177,154),(173,209),
    (55,215),(-13,207),(-14,146),(126,144),(126,54),(93,53)
]])
# Complete the east ends without renumbering the older streets or residents.
MYT = 159
EAST = [[old[-1],point(MYT,v)] for old,v in zip(
    [THIRD,FOURTH_EAST,FIFTH,SIXTH_EAST,SEVENTH], [28,52,90,114,140], strict=True)]
EIGHTH = [point(4,167),point(169,167)]
# The western arm of Ninth approaches Slonovaya at a shallower angle.
NINTH = [point(4,188),point(53,194),point(MYT,194)]
GREEK = [GREEK_NORTH[-1],point(4,201)]
SLON = [SLON_NORTH[-1],point(53,205)]
DEG_S = [point(117.5,28),DEGTYARNAYA[0]]
DEG_N = [DEGTYARNAYA[-1],point(117.5,204)]
MYTNINSKAYA = [point(MYT,28),NINTH[-1]]
AXES = [
    *[(f"{i}-я Рождественская улица",w,line)
      for i,(w,line) in enumerate(zip([6.4,7,6.6,6.4,6.4],EAST,strict=True),3)],
    ("8-я Рождественская улица",7,EIGHTH),
    ("9-я Рождественская улица",6.4,NINTH),
    ("Греческий проспект",7,GREEK),("Слоновая улица",8,SLON),
    ("Дегтярная улица",6.5,DEG_S),("Дегтярная улица",6.5,DEG_N),
    ("Мытнинская улица",7,MYTNINSKAYA),
]
ROADS = [(w,line) for _,w,line in AXES]
NAMES = [[name,w/2+1.5,line] for name,w,line in AXES]
PINS = [["Мытнинская улица",point(MYT,75)]]
for number,v in [(8,167),(9,194)]:
    for name in ("Рождественская","Советская"):
        PINS.append([f"{number}-я {name} улица",point(84,v)])

# Streetside houses face local +Z. Keep the long wings in the deeper blocks.
COURTS = [
    parcel(EIGHTH,82,-5.7,27,13,4,0),
    parcel(EAST[1],25,-5.7,18,15.8,3,0),
]
NE = NINTH[1:]
LOTS = [
    parcel(EIGHTH,17,5.7,14,7.4,4,"cream",""),
    parcel(EIGHTH,32,5.7,14.6,7.2,3,"ochre",""),
    parcel(EIGHTH,65,5.7,14,7.2,4,"cream","БУЛОЧНАЯ"),
    parcel(EIGHTH,81,5.7,16,8,3,"brick",""),
    parcel(EIGHTH,98,5.7,15.5,8.4,4,"pearl",""),
    parcel(EIGHTH,129,5.7,13,8,3,"rose",""),
    parcel(EIGHTH,142,5.7,11.6,7.6,4,"ochre",""),
    parcel(EIGHTH,129,-5.7,14,7,4,"brick",""),
    parcel(EIGHTH,143,-5.7,12,7,3,"cream",""),
    parcel(NINTH[:2],16,-5.4,14,7.2,3,"celadon",""),
    parcel(NINTH[:2],32,-5.4,16.6,8.1,4,"cream",""),
    parcel(NINTH[:2],24,5.4,22,7,3,"rose",""),
    parcel(NE,16,-5.4,15,8.7,4,"ochre",""),
    parcel(NE,32,-5.4,15.7,8.2,3,"brick",""),
    parcel(NE,49,-5.4,16.2,7,4,"chalk",""),
    parcel(NE,78,-5.4,12,7.8,3,"celadon",""),
    parcel(NE,92,-5.4,14,7.4,3,"pearl",""),
    parcel(NE,81,5.4,17,7.1,4,"ochre",""),
    parcel(GREEK,10,-5.7,12.6,8,3,"chalk",""),
    parcel(GREEK,31,-5.7,8.3,8.1,3,"brick",""),
    parcel(SLON,30,6.2,10,7,4,"cream","ЧАЙНАЯ"),
    parcel(DEG_N,32,-5.55,12,7,3,"rose",""),
    parcel(EAST[0],31,5.4,10,7,3,"brick",""),
    parcel(EAST[0],46,5.4,17,7.6,4,"cream",""),
    parcel(EAST[0],39,-5.4,24,8,3,"pearl",""),
    parcel(EAST[2],14,5.5,16,7,3,"celadon",""),
    parcel(EAST[2],15,-5.5,17,7,4,"brick",""),
    parcel(EAST[3],15,-5.4,18,7.2,3,"cream",""),
    parcel(EAST[4],18,-5.4,15,7,4,"pearl",""),
]
# The outer row faces back into the district, leaving open corners.
for s,w,tint in [(12,11,"ochre"),(34,9,"brick"),(46,13,"cream"),(74,12,"chalk"),
                 (99,10,"rose"),(125,13,"celadon"),(154,12,"brick")]:
    LOTS.append(parcel(MYTNINSKAYA,s,5.7,w,7.3,3,tint,""))

WALKS = []
LAMPS = []
for axis,a,b,d in [
    (EIGHTH,11,37,4.4),(EIGHTH,63,94,-4.4),(EIGHTH,124,146,4.4),
    (NINTH[:2],11,36,-4.1),(NE,12,46,-4.1),(NE,75,97,4.1),
    (GREEK,26,34,-4.4),(SLON,24,36,4.9),(DEG_N,26,38,-4.2),
    (MYTNINSKAYA,34,52,4.4),(MYTNINSKAYA,71,79,4.4),(MYTNINSKAYA,122,132,4.4),
    (EAST[0],29,50,4.1),(EAST[1],9,31,-4.4),(EAST[2],6,20,4.2),
    (EAST[3],6,21,-4.1),(EAST[4],6,22,-4.1),
]:
    WALKS.append(route(axis,a,b,d))
    LAMPS.append(offset(axis,(a+b)/2,-d))
