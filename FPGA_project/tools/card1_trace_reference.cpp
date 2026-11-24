// Offline reference trace generator. Requires the th15_web C++ game sources.
// The animation host is simplified: spawn completion is supplied at frame 15,
// and out-of-field removal is disabled so all radial samples can be packed.
// Laser acceleration is stepped for 90 frames after conversion.
#include "BulletState.hpp"
#include "LaserScene.hpp"
#include <cstdio>
using namespace th15;
struct Host:BulletFrameHost {
 MovingLaserRequest laser{};bool made=false;void play(i32)override{} bool interrupt(i32)override{return true;} bool bind_appearance(i32,i32)override{return true;} bool spawn_animation()override{return true;} bool emit_children(const BulletShooter&)override{return true;} bool cancel_bullet(i32)override{return true;} bool create_laser(const MovingLaserRequest& r)override{laser=r;made=true;return true;} i32 contact(BulletState&,bool)override{return 0;} bool animation_finished(bool)override{return false;} void cancellation_effect(i32,const Vec3&,const Vec3&)override{} void recycle()override{}
};
void trace(int small,bool is_laser){
 BulletShooter sh;sh.reset();sh.position={0,128,0};sh.sprite=5;sh.color=small?2:6;sh.count=small?15:48;sh.rows=1;sh.pattern=is_laser?5:3;sh.radius=24;sh.speed=.5f;
 auto &ts=sh.transforms; ts[0].type=2;ts[0].integers[0]=1; ts[1].type=1048576;ts[1].integers[0]=1;ts[2].type=0x80000000;ts[2].integers[0]=30;ts[3].type=2097152;ts[3].integers[0]=30;ts[3].floats={4,-999999,-999999,0};
 if(!is_laser){ts[4].type=0x80000000;ts[4].integers[0]=15;ts[5].type=2097152;ts[5].integers[0]=30;ts[5].floats={small?.6f:.7f,-999999,-999999,0};}
 else{ts[4].type=134217728;ts[4].integers={0,8,small?2:6,1};ts[4].floats={-999999,0,16,128};ts[5].type=16384;ts[5].integers={18,38,8,0};ts[5].floats={0,14,0,0};ts[8].type=4;ts[8].integers[0]=90;ts[8].floats={small?.04f:.05f,-999999,0,0};}
 Host host;BulletState state;Rng random;std::string error;Vec3 player={0,400,0};if(!state.initialize(sh,0,0,0,player,0,random,host,error)){fprintf(stderr,"init %s\n",error.c_str());return;}
 MovingLaserMotion laser; bool created=false;float accel=small?.04f:.05f; int laserAge=0;
 printf("[");for(int f=0;f<450;f++){
  if(f==15)state.spawn_animation_finished=true;
  if(!created){auto result=state.update({1,{0,0},{384,448},player,false},random,host,error);state.spawn.tick(nullptr);if(result==BulletFrameResult::error){fprintf(stderr,"update %s\n",error.c_str());return;}if(host.made){created=true;laser.position=host.laser.position;laser.angle=host.laser.angle;laser.speed=host.laser.speed;laser.length=host.laser.initial_length;laser.maximum_length=host.laser.maximum_length;laser.width=host.laser.width;laser.end_distance=host.laser.end_distance;laser.outside_delay.set(30000);laser.invulnerability.set(3);laser.set_velocity();}}
  else {if(laserAge<90){laser.speed+=accel;laser.set_velocity();}laser.advance(1);laserAge++;}
  if(f)printf(",");if(created)printf("[%.7g,%.7g,%.7g]",laser.position.x,laser.position.y-128,laser.length);else printf("[%.7g,%.7g,0]",state.motion.position.x,state.motion.position.y-128);
 }printf("]");
}
int main(){printf("[");for(int s=0;s<2;s++)for(int l=0;l<2;l++){if(s||l)printf(",");trace(s,l);}printf("]\n");}
