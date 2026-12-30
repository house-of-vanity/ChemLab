extends SceneTree
const G=preload("res://vessel_geometry.gd")
const W=preload("res://labware_models.gd")
func legacy(p:PackedVector2Array,y:float)->float:
 if p.is_empty():return 0.
 if y<=p[0].x:return p[0].y
 for i in range(1,p.size()):
  if y<=p[i].x:
   var a=p[i-1];var b=p[i]
   return lerpf(a.y,b.y,clampf((y-a.x)/maxf(.000001,b.x-a.x),0.,1.))
 return p[-1].y
func _initialize():
 var n=0;var exact=true;var longest=0
 for k in 9:
  var p=W.inner_profile(k,1.,2.)
  var prefix=G.radius_prefix(p)
  longest=maxi(longest,p.size())
  for i in range(-10,3000):
   var y=float(i)/1000.
   if G.radius_at_cached(p,prefix,y)!=legacy(p,y) and exact:print("FIRST MISMATCH ",k," y=",y," new=",G.radius_at_cached(p,prefix,y)," old=",legacy(p,y)," profile=",p);exact=false
   n+=1
  for v in p:exact=exact and G.radius_at_cached(p,prefix,v.x)==legacy(p,v.x);n+=1
 print("RADIUS_LOWER_BOUND ",exact," points=",n," longest=",longest)
 quit(0 if exact else 1)

