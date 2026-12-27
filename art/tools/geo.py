"""Shared local metric coordinate system, north = Blender +Y / Godot -Z."""
import math
R = 6371008.8
def project(lat,lon,origin):
    return (math.radians(lon-origin[1])*R*math.cos(math.radians(origin[0])),
            math.radians(lat-origin[0])*R)
def inverse(x,y,origin):
    return (origin[0]+math.degrees(y/R),
            origin[1]+math.degrees(x/(R*math.cos(math.radians(origin[0])))))
def bounds(tile, cfg, padding=50):
    x,y=project(*tile["center"],cfg["origin"])
    h=cfg["tile_size_m"]/2+padding
    s,w=inverse(x-h,y-h,cfg["origin"]); n,e=inverse(x+h,y+h,cfg["origin"])
    return s,w,n,e
