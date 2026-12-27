// A twisting nickel ring, in an infinite photo studio.
#include <cmath>
#include <cstdio>
#include <algorithm>
using namespace std;
using F=float;
struct V {
 F x,y,z;
 V operator+(V q) const{return {x+q.x,y+q.y,z+q.z};}
 V operator-(V q) const{return {x-q.x,y-q.y,z-q.z};}
 V operator*(F f) const{return {x*f,y*f,z*f};}
 F dot(V q) const{return x*q.x+y*q.y+z*q.z;}
 V norm()const{return (*this)*(1/sqrtf(dot(*this)));}
};
void rot(F& x,F& y,F t){F s=sinf(t),c=cosf(t),r=x*c-y*s;y=y*c+x*s;x=r;}
F sat(F x){return max(0.f,min(1.f,x));}
F len(F x,F y){return sqrtf(x*x+y*y);}
F map(V p,F a){
 rot(p.x,p.y,a*.5f);
 rot(p.y,p.z,.53f+.43f*sinf(a));
 F r=len(p.x,p.y),t=atan2f(p.y,p.x);
 F x=r-1.07f+.22f*cosf(3*t), y=p.z+.48f*sinf(3*t);
 rot(x,y,t*1.5f+a);
 return (len(x*1.2f,y*.86f)-.41f)*.57f;
}
V sky(V r,F a){
 rot(r.x,r.z,a+.5);
 F g=r.y;
 V c=V{.004,.014,.06}+V{.07,.16,.9}*powf(sat(.48+g*.53),3);
 if(g<-.15)c=V{.02,.035,.10}+V{.58,.75,1}*powf(sat(-g),2);
 c=c+V{1,1,1}*(.68f*expf(-fabs(g-.23f)*6));
 c=c+V{1.9,2,2}*sat((.11-fabs(g-.34))*95)*sat((.8-fabs(r.x))*140);
 c=c+V{2,2,2}*sat((.08-fabs(g+.25))*110)*sat((.93-fabs(r.z))*90);
 c=c+V{.9,.25,.74}*expf(-fabs(g+.36)*12)*sat(1-r.x*2);
 if(fabs(r.x)<.23 && r.z<-.1 && g>0)c=c+V{1.1,1.4,2};
 if(fabs(r.z-.4)<.15 && g>0)c=c+V{1,1,1};
 return c;
}
V trace(F u,F v,F a){
 V ray=V{u,v,4.05}.norm(),o={0,0,-5.4};
 V col=V{.0005,.004,.10}+V{.002,.04,.91}*sat(1.13f+.3f*v-.32f*len(u,v));
 F dist=3.58f;
 for(int i=0;i<62;i++){
  V p=o+ray*dist;
  F d=map(p,a);
  if(d<.001){
   const F h=.001f;
   V n=V{map(p+V{h,0,0},a)-map(p-V{h,0,0},a),map(p+V{0,h,0},a)-map(p-V{0,h,0},a),map(p+V{0,0,h},a)-map(p-V{0,0,h},a)}.norm();
   V reflected=ray-n*(2*ray.dot(n));
   F occ=sat(map(p+n*.37,a)*5);
   col=sky(reflected,a)*(.3f+.72f*occ)+V{.36,.6,1}*powf(sat(1+n.dot(ray)),4);
   break;
  }
  dist+=d;
  if(dist>7.4)break;
 }
 return col;
}
const int W=960,H=540;
int main(){
 unsigned char frame[H][W][3];
 for(int f=0;f<120;f++){
 F a=f/120.f*6.2831853f;
 #pragma omp parallel for
 for(int j=0;j<H;j++)for(int i=0;i<W;i++) {
  V col=trace((i-W*.5f)*2.76f/H,(H*.5f-j)*2.76f/H,a);
  int k=0;
  for(float c:{col.x,col.y,col.z})frame[j][i][k++]=255*sqrtf(sat(c));
 }
 fwrite(frame,1,sizeof frame,stdout);
 }
}
