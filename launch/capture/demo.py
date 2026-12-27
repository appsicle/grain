from pathlib import Path
import math
def drag(x,y,X,Y,n=36):
 out=[f'move {x} {y}','wait 5',f'mousedown {x} {y}']
 for j in range(n):
  t=.5-.5*math.cos(math.pi*(j+1)/n)
  out.append('slide %d %d'%(x+t*(X-x), y+t*(Y-y)-65*math.sin(t*math.pi)))
 out.append(f'mouseup {X} {Y}')
 return ';'.join(out)
D={
'board':'wait 30;shot BOARD.png;wait 10;'+drag(640,410,835,380)+';wait 18;rightclick 835 380 flip;wait 41;click 835 380 face;wait 40;click 835 380 open;wait 53;shot LIGHT.png;'+ ';'.join(['key 124 next;wait 9']*11)+';wait 12;double 620 405 zoom;wait 39;key 53;wait 46;button 98;wait 20',
'world':'wait 20;button 11 earth;wait 70;shot EARTH.png;'+drag(720,381,320,340,55)+';wait 19;move 602 413;pinch 1.5;wait 44;'+drag(502,380,822,405,42)+';wait 42;pinch -0.85;wait 68',
'roll':'wait 20;button 95;wait 60;shot ROLL.png;move 615 410;pinch 1.3;wait 35;'+drag(900,400,220,420,52)+';wait 20;button 61;wait 8;letter t;wait 5;letter o;wait 6;letter k;wait 5;letter y;wait 5;letter o;wait 48;shot SEARCH.png;key 36;wait 4;key 124;wait 35;key 124;wait 12;key 124;wait 12;key 124;wait 12;key 124;wait 30',
'pin':'wait 10;click 1015 590;wait 65;shot GRID.png;cmdclick 100 189;wait 14;shift 520 200;wait 35;shot BULK.png;button 99;wait 62;shot PIN.png;button 97;wait 39;button 97;wait 44;shot TWO.png;button 97;wait 44;shot THREE.png;button 97;wait 38;button 97;wait 30',
'pick':'wait 10;button 12;wait 64;shot PICK.png;key 124;wait 24;letter k;wait 22;letter x;wait 22;key 36;wait 43;key 36;wait 39;key 36;wait 37;button 94;wait 38;button 101;wait 50;shot ICE.png;click 1146 46;wait 32;click 1170 46;wait 32;click 1194 46;wait 32;click 1218 46;wait 32'}
for name,p in D.items():
 Path(name+'.script').write_text(p.replace('shot ','shot '+str(Path.cwd())+'/'))
