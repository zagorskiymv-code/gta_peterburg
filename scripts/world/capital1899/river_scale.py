"""Rebase northern blocks after the original parcel subdivision, in game metres."""
from shapely import Point
from shapely.affinity import translate

NORTH = 40


def north(row):
    x,z,*tail = row
    return (x,z-NORTH,*tail)


def shifted(shape):
    return translate(shape, yoff=-NORTH)


def north_line(points):
    return [north(p) for p in points]


class Delta:
    def __init__(self, land):
        self.land = land

    def point(self, row):
        return north(row) if self.land.covers(Point(row[:2])) else row

    def line(self, points):
        route = [self.point(p) for p in points]
        if points[0] == (-466.7,-661) and points[-1] == (-428,-771):
            # Follow the old street past the two houses before making
            # the small turn onto the longer Tuchkov crossing.
            route.insert(1,(-456.85,-689))
        return route

    def patch(self, polygon):
        return shifted(polygon) if self.land.covers(polygon.representative_point()) else polygon
