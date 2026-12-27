from PIL import Image
import random,datetime,os
random.seed(19)
cities=[(35.68,139.69,[15,14,16,23,36,37,38,45,46,27,22,25]),(35.0116,135.768,[13,36,27,30,38,34,18]),(21.306,-157.85,[10,8,9,11,24,30,49,52,53,23]),(40.714,-74.006,[42,43,44,45,46,47,23,25,38,27]),(46.68,7.86,[1,7,17,2,18,12,31,50,51,19,54,55,23]),(37.98,23.72,[5,40,41,39,36,35,33,38,24]),(36.17,-115.14,[4,48,3,45,46,47,27]),(48.85,2.35,[6,25,26,34,38,37,27,19,30,35]),(-33.87,151.21,[10,8,9,11,49,52,24,23]),(1.29,103.85,[14,16,23,35,37,22,46,45]),(51.508,-.12,[19,27,25,38,33,37,23,30]),(37.775,-122.419,[3,19,24,23,25,27,34,38,49,53,55])]
rows=[]
for trip in range(48):
 y,x,options=cities[trip%12]
 n=[60,27,47,36,42,24,25,17,21,13,19,22][trip%12]
 for i in range(n):
  k=random.choice(options)
  if i==0: start=(datetime.datetime(2021,5,14)+datetime.timedelta(days=trip*39)).timestamp()
  t=start+3000*i
  if i in [4,5,6]: k=rows[-1][1]; t=rows[-1][0]+1
  rows.append([t,k,y,x,8])
for j,p in enumerate([[15,27,13,36,45,30],[10,52,24,49,8,23],[7,17,27,19,1,18],[42,43,44,23,37,46]]):
 seq=[r for r in rows if r[2]==cities[[0,2,4,3][j]][0]]
 for slot,k in enumerate(p):
  row=seq[-(slot*len(seq)//6)-2];row[1]=k;row[4]=12
  if j==0 and slot==0: seq[-1][1]=14
with open('stills/list.tsv','w') as out:
 for t,k,y,x,flags in rows:
  im=Image.open('stills/%s.jpg'%k)
  print(int(t),y,x,*im.size,flags,0,k,str(k)+'.jpg',sep='\t',file=out)
