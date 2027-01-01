// iPhone用ストア画像：out/ に6.9インチ用（1320×2868）、out63/ に6.3インチ用（1206×2622）
import {chromium} from 'playwright-core';import fs from 'fs';
import {C,P,phone,album,session,timetable,grid,home,wall,ring,ph2,F,css} from './ui.mjs';
const S=[
// 1 散らばった写真がスマホの中で片づく
{bg:'#9ED6F0',h:`<div class="hd" style="color:#123A55"><h2>板書の写真<o>、</o><br><mark>勝手に片づく<o>。</o></mark></h2><p>撮るだけで、授業ごとに自動整理</p></div>${ring(400,420,330,64,'#ffffff3d')}${ph2('x30',-36,262,150,-14)}${ph2('x3',322,252,152,13)}${ph2('bio',60,244,164,6)}${ph2('x13',208,250,150,-7)}${ph2('x34',-40,354,150,10,2)}${ph2('phys',92,338,164,-9,3)}${ph2('x17',338,350,150,-10,2)}${ph2('x37',228,350,142,9,2)}${ph2('x31',-62,500,124,-9)}${ph2('econ',386,520,124,9)}${ph2('x2',-66,690,124,8)}${ph2('x23',388,720,124,-8)}${ph2('math1',-60,850,120,-7)}${ph2('x33',384,880,120,8)}`+phone(album,{style:'--s:.86;left:37px;top:424px;z-index:5'})},
// 2 テスト前
{bg:'#9ED6F0',h:`${ring(40,760,300,58,'#ffffff3d')}<div class="hd" style="color:#123A55"><h2>テスト前<o>、</o><br><mark>もう探さない<o>。</o></mark></h2><p>第1回、第2回…と授業の回ごとに並ぶ</p></div>`+phone(session,{style:'--s:.9;left:39px;top:278px'})+`<div class="tag" style="right:14px;top:866px;transform:rotate(-4deg)">PDFにまとめて<br><b>友だちに共有</b></div>`},
// 3 ウィジェット（文字は下）
{bg:'#9ED6F0',h:`${ring(440,250,270,56,'#ffffff3d')}`+phone(wall,{style:'--s:.93;left:22px;top:-100px',bg:'linear-gradient(165deg,#5aa7cf,#2C6B8C 55%,#1A4766)'})+`<div class="hd b" style="color:#123A55"><h2>次の授業まで<o>、</o><br><mark>あと何分？</mark></h2><p>ホーム画面を見るだけでわかる</p></div>`},
// 4 時間割
{bg:'#9ED6F0',h:`${ring(20,520,280,56,'#ffffff3d')}<div class="hd" style="color:#123A55"><h2>時間割も<o>、</o><br><mark>すぐできる<o>。</o></mark></h2><p>土曜日の授業も、補講も登録できる</p></div>`+phone(timetable,{style:'--s:.9;left:39px;top:278px'})+`<div class="tap" style="left:204px;top:721px"></div><div class="tag" style="left:110px;top:868px;transform:rotate(-2deg)"><b>空きマスをタップで追加</b></div>`},
// 5 除外（拡大）
{bg:'#9ED6F0',h:`${ring(430,820,300,60,'#ffffff3d')}<div class="hd" style="color:#123A55"><h2>混ざった写真は<o>、</o><br><mark>外すだけ<o>。</o></mark></h2><p>iPhoneの写真アプリからは消えません</p></div>`+phone(grid,{style:'--s:.72;left:67px;top:292px',cls:'full'})},
// 6 プライバシー
{bg:'#9ED6F0',h:`${ring(220,630,300,66,'#ffffff3d')}<div class="hd" style="color:#123A55"><h2>写真は、スマホの<br><mark>外に出ない<o>。</o></mark></h2><p>整理は端末の中だけ。会員登録もなし</p></div>`+phone(home,{style:'--s:.74;left:71px;top:296px',cls:'full'})},
];
const b=await chromium.launch({executablePath:process.env.CH});
fs.mkdirSync('out63',{recursive:true});
await Promise.all(S.map(async(s,i)=>{const f=`s${i+1}.html`,n=String(i+1).padStart(2,'0');
fs.writeFileSync(f,`<!doctype html><html lang="ja"><meta charset="utf-8">${F('inter/400','inter/500','inter/600','inter/700','noto-sans-jp/400','noto-sans-jp/500','noto-sans-jp/600','noto-sans-jp/700','line-seed-jp/700','line-seed-jp/800')}<style>${css}</style><body style="background:${s.bg}">${s.h}</body></html>`);
const pg=await b.newPage({viewport:{width:440,height:956},deviceScaleFactor:3});await pg.goto('file://'+process.cwd()+'/'+f);await pg.evaluate(()=>document.fonts.ready);await pg.screenshot({path:`out/${n}.png`});
await pg.setViewportSize({width:402,height:874});await pg.addStyleTag({content:`html{zoom:${402/440};background:${s.bg}}body{height:958px!important}`});await pg.screenshot({path:`out63/${n}.png`});await pg.close();}));
await b.close();
