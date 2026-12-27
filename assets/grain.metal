#include <metal_stdlib>
using namespace metal;
struct Inst { float4 rect, uv, tint; float radius, mix, fx; uint kind; };
struct Uni { float2 view; float time, scale; float4 loupe; uint overviewEdge; float bottom; };
struct V { float4 pos [[position]]; float2 p; float2 uv; float2 px; uint id [[flat]]; };
constant float2 Q[6] = { {0,0},{1,0},{0,1},{1,0},{1,1},{0,1} };
vertex V vs(uint v [[vertex_id]], uint i [[instance_id]], const device Inst *I [[buffer(0)]], constant Uni &U [[buffer(1)]]) {
  Inst s = I[i]; uint k = s.kind & 255; V o; float2 q = Q[v]; float pad = 0;
  if (k == 14) pad = 19; else if (k == 11) pad = 58*s.uv.w; else if (k == 0) pad = .5 + max(0.f, s.fx) * 26; else if (k == 6) pad = 60; else if (k == 1) pad = 1;
  float2 xy, sz = s.rect.zw;
  if (k == 7) { float2 a = s.rect.xy, b = s.rect.zw, d = b - a; float l = max(length(d), .001); d /= l; float2 n(-d.y, d.x); float w = s.radius + 1.5; xy = a - d * w + d * (l + 2 * w) * q.x + n * (q.y * 2 - 1) * w; o.p = xy; o.uv = 0; }
  else { float2 lo = s.rect.xy - pad, full = sz + 2 * pad; xy = lo + full * q; o.p = xy - s.rect.xy - sz * .5; o.uv = mix(s.uv.xy, s.uv.zw, q);
    if (k == 11 || k == 13) {
      float2 ctr=s.rect.xy+sz*.5f;
      float2 d=xy-ctr;
      // Bits 14..22 encode the print's projected width during a flip.
      float fold=k==11 ? float((s.kind>>14)&511u)/511.f : s.mix;
      d.x*=1.f-fold;
      float cs=cos(s.radius),sn=sin(s.radius);
      xy=ctr+float2(d.x*cs-d.y*sn,d.x*sn+d.y*cs);
    }
    if (k == 2 && s.fx != 0) { float2 c = s.rect.xy + sz * .5, d = xy - c; float cs = cos(s.fx), sn = sin(s.fx); xy = c + float2(d.x * cs - d.y * sn, d.x * sn + d.y * cs); }
    if (k == 6) { float2 c = s.rect.xy + sz * .5; float2 t = s.uv.xy; float2 n = (xy - c) / max(sz.x, sz.y); float z = 1 + dot(n, t) * .55; xy = c + (xy - c) / z; } }
  o.px = xy; o.id = i; o.pos = float4(xy / U.view * float2(2, -2) + float2(-1, 1), 0, 1); return o;
}
static float box(float2 p, float2 h, float r) { r = min(r, min(h.x, h.y)); float2 q = abs(p) - h + r; return length(max(q, 0.f)) + min(max(q.x, q.y), 0.f) - r; }
static float3 film(float t) { return .5 + .5 * cos(6.2831 * (t + float3(0, .33, .67))); }
constexpr sampler S(filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(4));
// One picture out of a sheet of `n` by `n` cells, `res` texels each. The mip is chosen by hand and
// samples stay half a texel inside the cell, so neighbours never bleed in.
static float3 cell(texture2d_array<float> t, uint n, float res, uint per, float slot, float2 uv, float px) {
  uint z = uint(slot + .5); float lod = clamp(log2(res / max(px, 1.f)), 0.f, 3.f); float in = .5 * exp2(ceil(lod)) / res; uv = clamp(uv, in, 1 - in);
  return t.sample(S, (float2(z % n, (z / n) % n) + uv) / n, z / per, level(lod)).rgb; }
static float3 overview(texture2d_array<float> t, constant Uni &U, float slot, float2 uv, float px) {
  uint edge = U.overviewEdge;
  uint n = 4096u / edge;
  return cell(t, n, float(edge), n * n, slot, uv, px);
}
static float3 tier(float slot, texture2d_array<float> mid, texture2d_array<float> hi, float2 uv, float px) { return slot < 1023.5 ? cell(mid, 16, 256, 256, slot, uv, px) : cell(hi, 8, 512, 64, slot - 1024, uv, px); }
// The small fragment functions also run in dedicated passes for dense strips and galleries.
static float4 gridPixel(V v, Inst s, constant Uni &U, texture2d_array<float> small, const device Inst *I) {
    float2 h=s.rect.zw*.5;
    float aa=.75/U.scale;

    if(v.px.y < 82 || v.px.y > U.view.y - U.bottom || v.px.x < 28 || v.px.x > U.view.x - 28) return 0;
    float stride = s.rect.z, gap = s.radius;
    float2 p = (v.p + h)/stride;
    float id = s.uv.x + floor(p.y);
    float2 q = fract(p);
    float2 local = (q - .5) * stride;
    float size = stride-gap;
    float alpha = s.tint.a;
    if (gap > 0) alpha *= 1 - smoothstep(-aa,aa,max(abs(local.x),abs(local.y))-size*.5);
    if (s.uv.z >= 0 && (id<s.uv.z || id>=s.uv.w)) alpha *= 1 - .30*s.mix;
    float3 rgb=overview(small,U,(id < s.uv.y ? id : fmod(id,s.uv.y)),local/size+.5,size*U.scale);
    if (U.loupe.w > 0) {
      const device uchar *selected = reinterpret_cast<const device uchar *>(I + uint(U.loupe.w));
      if (selected[uint(id)] == 2) return 0;
      if (selected[uint(id)] == 1) {
        float edge = smoothstep(size*.5 - 1.5, size*.5 - .35, max(abs(local.x),abs(local.y)));
        rgb = mix(rgb, float3(.24,.44,1),.14+.8*edge);
      }
    }
    return float4(rgb*alpha,alpha);
  }

static float4 photoPixel(V v, Inst s, constant Uni &U, texture2d_array<float> small, texture2d_array<float> mid, texture2d_array<float> hi) {
    float2 h=s.rect.zw*.5;
    float aa=.75/U.scale;

    float d = box(v.p, h, s.radius), a = smoothstep(aa, -aa, d); float lift = max(0.f, s.fx);
    float2 q = v.p / s.rect.zw + .5; float3 c = s.tint.rgb;
    if (a > 0) {
      float3 glass = c; float px = s.rect.z * U.scale; float2 uv = q;
      if (s.mix > 0) {
        float3 ph;
        if(s.uv.z >= 1 && s.uv.w >= 1) ph = tier(s.uv.z-1, mid, hi, uv, px);
        else {
        ph = overview(small, U, s.uv.x, uv, px);
        if (s.uv.y >= 1) ph = tier(s.uv.y - 1, mid, hi, uv, px); if (s.uv.z >= 1 && s.uv.w > 0) ph = mix(ph, tier(s.uv.z - 1, mid, hi, uv, px), s.uv.w);
        }
        glass = mix(c, ph, s.mix);
      }
      if (s.rect.z > 44) { float e = smoothstep(-1.1f, -.1f, d); glass = mix(glass, mix(float3(1), film(q.x * .5 + q.y * .35), .35), e * (.22 + .6 * min(1.f, lift))); }
      c = glass;
    }
    float alpha = a * s.tint.a;
    if (lift > 0 && a < 1) { float sh = box(v.p - float2(0, 7 * lift), h, s.radius + 2); float sa = .42 * lift * (1 - smoothstep(-6.f, 20.f * lift, sh)) * s.tint.a; float3 sc = float3(.10, .06, .34); float o = alpha + sa * (1 - alpha); return float4(c * alpha + sc * sa * (1 - alpha), o); }
    return float4(c * alpha, alpha);
  }

fragment float4 gridFS(V v [[stage_in]],const device Inst *I [[buffer(0)]],constant Uni &U [[buffer(1)]],
    texture2d_array<float> small [[texture(0)]]) {
    return gridPixel(v,I[v.id],U,small,I);
}
fragment float4 tileFS(V v [[stage_in]],const device Inst *I [[buffer(0)]],constant Uni &U [[buffer(1)]],
    texture2d_array<float> small [[texture(0)]],texture2d_array<float> mid [[texture(1)]],texture2d_array<float> hi [[texture(15)]]) {
    if (any(v.px < float2(20,74)) || any(v.px > U.view-float2(20,U.bottom-8))) return 0;
    return photoPixel(v,I[v.id],U,small,mid,hi);
}
// A sheet of brushed steel. Lighting follows the pointer in window space.
static float4 steelPixel(V v, Inst s, constant Uni &U) {
  float2 uv=v.p/s.rect.zw+.5f, h=s.rect.zw*.5f;
  float d=box(v.p,h,19.f), aa=.75f/U.scale;
  float a=1-smoothstep(-aa,aa,d);
  float band=uv.x+.18f*uv.y;
  float3 col=mix(float3(.63,.71,.83),float3(.92,.951,.99),.54f-.46f*cos(18*band+1.1f));
  float2 light=uv-s.uv.xy;
  col+=.12f*exp(-dot(light,light)*9.f);
  col+=.049f*sin(band*21.f+uv.y*7.f);
  float arc=uv.x+.43f*uv.y-.90f-.05f*s.uv.x;
  col+=film(arc*12.f+.49f)*.082f*exp(-arc*arc*930.f);
  float2 seed=float2(floor(v.px.x/100.f),floor(v.px.y*U.scale));
  float br=fract(52.982f*fract(dot(seed,float2(.06711,.005837))));
  float grain=fract(52.982f*fract(dot(v.px*U.scale,float2(.06711,.005837))));
  col+=(br-.5f)*.028f+(grain-.5f)*.024f+.014f*sin(v.px.y*4.7f);
  col-=.16f*exp(d*.17f);
  col+=.31f*exp(-abs(d+2.f)*1.3f);
  return float4(col*a,a);
}

// A separate light and contact shadow travel with each print. All of the
// pieces share a transform, so the paper, image, label and magnet stay aligned.
static float4 printPixel(V v, Inst s, constant Uni &U, uint slot,
                         texture2d_array<float> small, texture2d_array<float> mid, texture2d_array<float> hi) {
  float z=s.uv.w, aa=.72f/(U.scale*z), lift=s.mix;
  float2 p=v.p/z,h=s.rect.zw*(.5f/z);
  float edge=box(p,h,2.f);
  float2 pp=p-float2(3.f+lift*6.f,6.f+lift*12.f);
  float cast=box(pp,h,5.f);
  float a=(.37f-.15f*lift)*(1-smoothstep(-4.f,9.f+19.f*lift,cast));
  a+=.29f*(1-smoothstep(-6.f,17.f+19.f*lift,cast));
  float3 rgb=float3(.055,.077,.157);
  if(edge<aa) {
    a=mix(a,1.f,1.f-smoothstep(-aa,aa,edge));
    float sheen=(p.x/h.x*.62f+p.y/h.y*.46f-s.fx);
    float gloss=exp(-sheen*sheen*7.f)*(.063f+lift*.085f);
    float2 size=2*h-float2(20,37),q=(p+h-float2(10,10))/size;
    float relief=smoothstep(-1.9f,0.f,edge);
    rgb=float3(.968,.974,.989)-.037f*q.y-.026f*q.x+gloss;
    rgb-=.13f*relief*max(p.y/h.y,0.f);
    float paper=fract(52.982f*fract(dot(v.px*U.scale,float2(.06711,.005837))));
    rgb+=(paper-.5f)*.032f;
    if ((slot&32u)!=0u) {
      float rule = abs(fract((p.y-4.f)*.05f)-.5f);
      rgb-=float3(.080,.062,.023)*(1.f-smoothstep(.003f,.04f,rule));
      rgb-=float3(.032,.17,.14)*(1.f-smoothstep(.15f,1.1f,abs(p.x+h.x-9.f)));
      float2 mark=abs(p-float2(0,h.y-19.f))-float2(30.f,9.f);
      float rim=abs(max(mark.x,mark.y));
      rgb=mix(rgb,float3(.11,.26,.62),.71f*(1.f-smoothstep(.18f,1.f,rim)));
    } else if(all(q>=0.f)&&all(q<=1.f)) {
      float2 uv=(q-.5f)*size/max(size.x,size.y)+.5f;
      float3 ph=s.tint.rgb;
      float px=max(s.rect.z,s.rect.w)*U.scale;
      if (s.uv.x>=0.f) ph=overview(small,U,s.uv.x,uv,px);
      if (s.uv.y>=1.f) ph=mix(ph,tier(s.uv.y-1,mid,hi,uv,px),s.uv.z);
      float frame=min(min(q.x,1-q.x)*size.x,min(q.y,1-q.y)*size.y);
      rgb=ph*(.93f+.07f*smoothstep(.0f,1.2f,frame))+(.98f-ph)*(gloss+.055f*smoothstep(.35f,.36f,-sheen));
      if((slot&8u)!=0u) {
        float2 x=(q-float2(.14,.83))*size;
        rgb*=1-.45f*(1-smoothstep(12.f,13.f,length(x)));
        if(x.x>=-3&&x.x+1.55f*abs(x.y)<6)rgb=1;
      }
    }
    if ((slot&32u)==0u && h.x>82.f && abs(p.y-h.y+13.5f)<4.5f && abs(p.x-h.x+27.f)<15.f) {
      float bar=fract(floor(p.x)*.613f);
      if(bar>.49f)rgb*=.55f;
    }
    if((slot&16u)!=0u && edge>-4.f)rgb=float3(.08,.31,1);
  }
  uint j=slot&7u;
  float2 m=p+float2(.023f*h.x,h.y-8);
  if((slot&32u)!=0u) { a*=s.tint.a; return float4(rgb*a,a); }
  if(j==1u||j==4u) {
    float2 t=float2(m.x+.105f*m.y,m.y-.105f*m.x);
    float fibers=fract(sin(floor(t.y*.67f)*43.71f)*124.82f);
    float strip=max(abs(t.x)-h.x*.55f+fibers*4,abs(t.y)-18.f);
    if(strip<aa){
      float3 dye=j==1u?float3(.21,.40,1):float3(.51,.24,.98);
      dye+=.046f*sin(t.x*2.5f+t.y*2.5f)+.034f*fibers;
      float opacity=(.77f+.17f*smoothstep(-2.f,0.f,strip))*(1-smoothstep(-aa,aa,strip));
      float alpha=opacity+(1-opacity)*a;
      rgb=(dye*opacity+rgb*a*(1-opacity))/max(alpha,.0001f);a=alpha;
    }
  } else if(abs(m.x)<36.f && abs(m.y)<40.f) {
    float dist=length(m),shadow=length(m-float2(2,7));
    rgb*=.50f+.50f*smoothstep(10.f,26.f,shadow);
    if(dist<18.f+aa){
      float3 dye=j==0u?float3(1,.03,.13):j==2u?float3(.96,.035,.014):j==3u?float3(1,.024,.41):float3(.0,.83,.43);
      float2 q=m/18.f;
      float nz=sqrt(max(0.f,1-dot(q,q)));
      float light=clamp(.74f-.50f*q.y+.29f*nz-.12f*q.x,.25f,1.28f);
      float3 bead=dye*light;
      float2 spot=(q-float2(-.20f+.13f*s.fx,-.66f))*float2(3.5,6.1);
      bead+=.91f*exp(-dot(spot,spot))+.22f*max(0.f,-q.y)*nz;
      bead+=.52f*exp(-abs(dist-17.25f)*1.7f);
      float opacity=1-smoothstep(18.f-aa,18.f+aa,dist);
      rgb=mix(rgb,bead,opacity);a=mix(a,1.f,opacity);
    }
  }
  a*=s.tint.a;
  return float4(rgb*a,a);
}

fragment float4 fs(V v [[stage_in]], const device Inst *I [[buffer(0)]], constant Uni &U [[buffer(1)]],
  texture2d_array<float> small [[texture(0)]], texture2d_array<float> mid [[texture(1)]], texture2d<float> glyphs [[texture(2)]], texture2d_array<float> hi [[texture(15)]],
  array<texture2d<float>, 8> art [[texture(3)]], array<texture2d<float>, 4> big [[texture(11)]]) {
  Inst s = I[v.id]; uint k = s.kind & 255, ix = s.kind >> 8; float aa = .75 / U.scale; float2 h = s.rect.zw * .5;
  if (ix & 32768) {
    if(length(v.px-U.loupe.xy)>U.loupe.z-1)return 0;
    ix &= 32767;
  }
  if (k == 11) return printPixel(v,s,U,ix,small,mid,hi);
  if (k == 12) return steelPixel(v,s,U);
  if (k == 14) {
    float d = box(v.p,h,s.radius);
    float shadow = .29f * (1-smoothstep(-7.f,13.f,box(v.p-float2(0,5),h,s.radius)));
    float fill = 1-smoothstep(-aa,aa,d);
    float3 col = mix(float3(.785,.833,.920),float3(.992,.998,1),.55f-.7f*v.p.y/h.y);
    col += .14f*exp(-abs(d+1.2f)*1.7f);
    col += .052f*smoothstep(-2.f,1.f,-v.p.y);
    col -= .32f*exp(-abs(d+.18f)*3.f);
    float a = fill*.91f;
    return float4(col*a+float3(.081,.102,.173)*shadow*(1-a),a+shadow*(1-a));
  }
  if (k == 10) return gridPixel(v,s,U,small,I);
  if (k == 0 || k == 6) { // photos never leave the window, or the magnifying glass
    float2 lo(20, 74), hi = U.view - float2(20, U.bottom-8); if (any(v.px < lo) || any(v.px > hi)) return 0;
    if (k == 0 && ix == 1 && length(v.px - U.loupe.xy) > U.loupe.z - 1) return 0; }
  if (k == 0) return photoPixel(v,s,U,small,mid,hi);
  if (k == 1) {
    if(ix==8 && all(abs(v.p)<h-s.radius-s.fx)) return 0;
    if(ix==1 && s.radius==0 && s.mix==0 && all(abs(v.p)<h-aa)) {
        float4 c=mix(s.tint,s.uv,v.p.y/s.rect.w+.5);
        return float4(c.rgb*c.a,c.a);
    }
    float d = box(v.p, h, s.radius), a = smoothstep(aa, -aa, d); float4 c = s.tint; float2 q = v.p / s.rect.zw + .5;
    if (ix & 1) c = mix(s.tint, s.uv, q.y);                                             // vertical gradient
    if (ix & 2) { float g = smoothstep(.5, .46, q.y) * .55 + smoothstep(.6, 1., q.y) * .16; c.rgb += g * (1 - c.rgb); }  // gel
    if (s.mix > 0) { float b = smoothstep(-s.mix - aa, -s.mix + aa, d); if (ix & 4) { c = float4(s.tint.rgb, s.tint.a * b); } else c.rgb = mix(c.rgb, float3(1), b * .7); }
    if (ix & 8) { float e = smoothstep(-s.fx, 0.f, d); c = float4(s.tint.rgb, s.tint.a * e * e); }  // inner shadow
    a *= c.a; return float4(c.rgb * a, a); }
  if (k == 2) { float4 c = art[ix].sample(S, v.uv);
    if(ix >= 4 && ix <= 6) {
      float t = v.uv.x + .32f*v.uv.y - s.radius;
      float beam = exp(-t*t*110.f);
      if(ix==4 && c.b-c.r > .21f && c.b > .5f) {
        // Cobalt enamel with a mirror horizon and a moving strip of reflected sky.
        float h = v.uv.y+.05f*v.uv.x-.025f;
        float3 upper=mix(float3(.035,.09,.57),float3(.62,.93,1),smoothstep(.20f,.509f,h));
        float3 lower=mix(float3(.01,.06,.35),float3(.31,.62,1),smoothstep(.51f,.81f,h));
        c.rgb=mix(c.rgb,mix(upper,lower,smoothstep(.506f,.515f,h)),.91f);
      }
      c.rgb+=c.a*beam*(ix==5 ? .08f : .22f);
      if(ix==4) {
        float2 q=abs((v.uv-float2(.24f+.065f*s.radius,.32f))*s.rect.zw);
        float2 r=abs((v.uv-float2(.78f-.05f*s.radius,.56f))*s.rect.zw);
        float star=exp(-2.f*sqrt(q.x*q.y)-.096f*length(q));
        star+=exp(-2.4f*sqrt(r.x*r.y)-.15f*length(r));
        c.rgb+=2.6f*star*c.a;
      }
    }
     c *= float4(s.tint.rgb, 1) * s.tint.a; if (s.mix > 0) c.rgb += c.a * s.mix * float3(.75, .8, 1); return c; }
  if (k == 3 || k == 13) { float a = glyphs.sample(S, v.uv).r * s.tint.a; return float4(s.tint.rgb * a, a); }
  if (k == 4) { float r = length(v.p / h); float a = r < 1 ? pow(1 - r, max(.2f, s.mix)) * s.tint.a : 0; if (s.fx > 0) { float w = s.fx; a = s.tint.a * smoothstep(w, 0.f, abs(r - s.radius)); } return float4(s.tint.rgb * a, a * (1 - s.uv.x)); }
  if (k == 5) {
    if (v.px.y < 80 || v.px.y > U.view.y - 124 || v.px.x < 26 || v.px.x > U.view.x - 26) return 0;
    float2 q = v.p / h * 1.18; float r = length(q);
    float3 light = normalize(float3(-.73, .50, .49));
    if (r > 1) {
      float glow = .52 * exp(-25 * (r - 1)) * (1 - smoothstep(1.10f, 1.18f, r));
      return float4(float3(.25,.63,1) * glow, glow) * s.tint.a;
    }
    float z = sqrt(max(0.f, 1 - r * r));
    float3 n(q.x, -q.y, z); float ct = cos(s.uv.y), st = sin(s.uv.y);
    float3 w(n.x, n.y * ct + n.z * st, -n.y * st + n.z * ct);
    float lon = atan2(w.x, w.z) + s.uv.x, lat = asin(clamp(w.y, -1.f, 1.f));
    float2 t(fract(lon / 6.28318 + .5), .5 - lat / 3.14159);
    constexpr sampler earth(filter::linear, mip_filter::linear, s_address::repeat, t_address::clamp_to_edge);
    float lod = clamp(log2(4096.f / (6.28318 * h.x * U.scale * max(z,.12f))),0.f,4.f);
    float3 rgb = art[2].sample(earth,t,level(lod)).rgb;
    float3 data = art[3].sample(earth,t,level(lod)).rgb;
    float water = smoothstep(.19f,.81f,data.r), clouds = smoothstep(.04f,.91f,data.g);
    float closeUp = smoothstep(.36f,.91f,h.x/U.view.y);
    clouds *= 1 - .95f * closeUp;
    float dif = dot(n,light), day = smoothstep(-.22f,.27f,dif);
    float3 ocean = rgb * float3(.42,.92,1.46) + float3(.008,.062,.21);
    float3 terrain = rgb * float3(.92,1.13,1.07) + float3(.05,.034,.076);
    float3 base = mix(terrain,ocean,water);
    float spec = pow(max(0.f,dot(n,normalize(light+float3(0,0,1)))),65.f);
    base += water * spec * float3(.42,.63,.83);
    base = mix(base,float3(.94,.98,1),clouds*.37) * (.105 + day * (.65+.51*max(0.f,dif)));
    base += (1-day) * (float3(.018,.034,.108) + float3(.98,.76,.48)*smoothstep(.045f,.67f,data.b)*1.25);
    float fr = pow(1-z,2.65f);
    base += float3(.18,.59,1)*fr*(.76+.6*day) + float3(.32,.19,.63)*pow(1-z,6.f);
    float a = (1-smoothstep(.995f,1.f,r)) * s.tint.a;
    return float4(base*a,a);
  }
  if (k == 8) {
    float2 q = v.p / h; float d=length(q);
    float a = 1-smoothstep(.91f,1.f,d);
    float3 c = ix==0 ? float3(.77,.81,1) : ix==1 ? float3(.065,.065,.13) : ix==2 ? film(.62+q.x*.26-q.y*.19)*.75+.19 : ix==3 ? float3(.035,.20,.95) : float3(.88,.025,.145);
    c *= .96-q.y*.34;
    c += .78*exp(-18*dot(q+float2(.29,.50),q+float2(.29,.50))) + .50*smoothstep(.68f,.94f,d);
    return float4(c*a,a);
  }
  if(k == 9) {
    float2 q=v.p/h;
    float3 c=mix(float3(.013,.026,.081),float3(.085,.13,.34),max(0.f,1-dot(q,q)));
    float2 coord = floor(v.px * U.scale * .5);
    float3 p=fract(coord.xyx*float3(.1031,.1030,.0973));
    p += dot(p,p.yzx+33.33);
    float t=fract((p.x+p.y)*p.z);
    c+=.70*smoothstep(.9978f,1.f,t);
    c+=s.tint.rgb*(.12*max(0.f,q.x-q.y*.4));
    return float4(c*s.tint.a,s.tint.a);
  }
  if (k == 6) { float d = box(v.p, h, s.radius), a = smoothstep(aa, -aa, d); float2 q = v.p / s.rect.zw + .5; float3 c = s.tint.rgb;
    if (a > 0) { if (s.mix > 0) { float2 uv = (q - .5) / max(1.f, s.uv.z) + float2(s.uv.w, s.fx); float ta = float(big[ix].get_width()) / big[ix].get_height(), ra = s.rect.z / s.rect.w; if (ta > ra) uv.x *= ra / ta; else uv.y *= ta / ra; uv += .5; c = mix(c, big[ix].sample(S, uv).rgb, s.mix); }
      float g = q.x + q.y * .6 - .8 + s.uv.x * 1.3 + s.uv.y; c += .10 * exp(-g * g * 26); float e = smoothstep(-2.6f, -.4f, d); c = mix(c, mix(float3(1), film(q.x * .7 + q.y * .4 + s.uv.x), .35), e * .9); }
    float sh = box(v.p - float2(s.uv.x * -14, 20 + s.uv.y * -10), h, s.radius + 6); float sa = .40 * (1 - smoothstep(-18.f, 46.f, sh)) * s.tint.a; float al = a * s.tint.a; float3 sc(.10, .05, .34);
    return float4(c * al + sc * sa * (1 - al), al + sa * (1 - al)); }
  if (k == 7) { float2 a0 = s.rect.xy, b0 = s.rect.zw, pa = v.px - a0, ba = b0 - a0; float t = clamp(dot(pa, ba) / max(dot(ba, ba), .001f), 0.f, 1.f); float d = length(pa - ba * t) - s.radius; float a = smoothstep(aa, -aa, d) * mix(s.tint.a, s.uv.w, t); return float4(mix(s.tint.rgb, s.uv.rgb, t) * a, a); }
  return 0;
}
