"""生成精读页（单 HTML）与 SRT 字幕。

页面按「手机优先」设计，三个原则：
1. 句子由 Python 直接渲染进 HTML，不依赖 JS 生成——脚本被拦也能看见内容；
2. 单击 = 播放一次，循环是行内独立按钮，不与点击次数绑定；
3. 模式切换在手机上必须可见，否则无法切到双语。
"""
from __future__ import annotations

import base64
import html
import json
import os
import re
import tempfile
from pathlib import Path

from core.io_utils import atomic_write_text

HTML_TMPL = r"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; media-src 'self' data: blob:; img-src 'self' data:; object-src 'none'; base-uri 'none'">
<title>__TITLE__</title>
<style>
*{box-sizing:border-box;-webkit-tap-highlight-color:transparent}
:root{--bg:#faf8f5;--panel:#fff;--text:#1c1c1c;--sub:#6f6f6f;--line:#e8e3dc;
--accent:#b8532f;--hl:#fdf0e6}
html,body{margin:0;padding:0;background:var(--bg);color:var(--text);
font-family:-apple-system,"Segoe UI","Microsoft YaHei",system-ui,sans-serif;
-webkit-font-smoothing:antialiased}
header{position:sticky;top:0;z-index:10;background:rgba(250,248,245,.94);
backdrop-filter:blur(8px);border-bottom:1px solid var(--line)}
.bar{max-width:860px;margin:0 auto;padding:12px 24px;display:flex;align-items:center;gap:14px}
button{font:inherit;cursor:pointer;border:1px solid var(--line);background:var(--panel);
color:var(--text);border-radius:8px;padding:6px 12px;transition:.15s}
#play{width:42px;height:42px;border-radius:50%;display:grid;place-items:center;
background:var(--accent);color:#fff;border:none;font-size:13px;flex:none}
.progress{flex:1;height:26px;min-width:60px;display:flex;align-items:center;
cursor:pointer;position:relative;touch-action:none;
-webkit-user-select:none;user-select:none}
.track{position:relative;width:100%;height:6px;background:#e6e1d9;border-radius:99px}
#fill{position:absolute;left:0;top:0;right:0;bottom:0;background:var(--accent);
border-radius:99px;transform:scaleX(0);transform-origin:left center;will-change:transform}
#thumb{position:absolute;top:50%;left:0;width:12px;height:12px;margin:-6px 0 0 -6px;
border-radius:50%;background:#fff;border:2px solid var(--accent);
box-shadow:0 1px 3px rgba(0,0,0,.2);pointer-events:none;will-change:transform}
.progress.drag #thumb{background:var(--accent);border-color:#fff;
box-shadow:0 0 0 4px rgba(184,83,47,.18)}
.tm{font-size:12px;color:var(--sub);font-variant-numeric:tabular-nums;
flex:none;min-width:38px;line-height:1}
#tcur{text-align:right}
#tdur{text-align:left}
.modes{display:flex;border:1px solid var(--line);border-radius:8px;overflow:hidden;flex:none}
.modes button{border:none;border-radius:0;padding:6px 11px;font-size:13px;
color:var(--sub);background:transparent}
.modes button.on{background:var(--accent);color:#fff}
select{font:inherit;font-size:13px;padding:6px 8px;border:1px solid var(--line);
border-radius:8px;background:var(--panel);color:var(--text);flex:none}
main{max-width:860px;margin:0 auto;padding:28px 24px 120px}
h1{font-size:17px;font-weight:500;line-height:1.6;margin:0 0 6px}
.meta{font-size:12px;color:var(--sub);margin-bottom:18px}
.line{display:grid;grid-template-columns:54px 1fr auto;gap:12px;padding:11px 12px;
border-radius:10px;cursor:pointer;scroll-margin:130px;user-select:none}
.line:hover{background:rgba(0,0,0,.025)}
.line.active{background:var(--hl)}
.side{padding-top:3px;text-align:right}
.idx{font-size:11px;color:#b3aca2;font-variant-numeric:tabular-nums}
.ts{display:block;font-size:11px;color:#b3aca2;font-variant-numeric:tabular-nums;margin-top:2px}
.txt{position:relative}
.en{font-size:17.5px;line-height:1.6;margin:0}
.zh{font-size:14.5px;line-height:1.7;color:var(--sub);margin:5px 0 0}
.ph{display:none;position:absolute;left:0;top:4px;font-size:15px;color:#c9c2b8;letter-spacing:.35em}
.act{display:flex;gap:4px;align-items:flex-start;padding-top:1px}
.act button{width:30px;height:30px;padding:0;border-radius:8px;font-size:13px;
color:#a8a096;border-color:transparent;background:transparent;line-height:1}
.act button:active{background:rgba(0,0,0,.06)}
.line.looping .btn-loop{color:#fff;background:var(--accent);border-color:var(--accent)}
.line.reveal-zh .btn-zh{color:var(--accent);border-color:var(--line);background:var(--panel)}
body[data-mode="blind"] .txt .en,body[data-mode="blind"] .txt .zh{visibility:hidden}
body[data-mode="blind"] .txt .ph{display:block}
body[data-mode="blind"] .line.reveal-zh .txt .zh{visibility:visible}
body[data-mode="blind"] .line.reveal-zh .txt .ph{display:none}
body[data-mode="en"] .line:not(.reveal-zh) .zh{visibility:hidden}
.tip{position:fixed;bottom:0;left:0;right:0;background:rgba(250,248,245,.96);
border-top:1px solid var(--line);padding:9px 24px;font-size:12px;color:#9b948a;
text-align:center;backdrop-filter:blur(8px)}
kbd{font:inherit;font-size:11px;background:var(--panel);border:1px solid var(--line);
border-bottom-width:2px;border-radius:4px;padding:1px 5px;color:var(--sub)}
.warn{display:none;background:#fdecec;color:#a33;font-size:13px;padding:10px 24px;text-align:center}
@media(max-width:640px){
.bar{display:grid;grid-template-columns:auto auto 1fr auto;align-items:center;
gap:8px 10px;padding:10px 14px}
#play{grid-column:1;grid-row:1}
#tcur{grid-column:2;grid-row:1;font-size:11.5px;min-width:34px}
#progress{grid-column:3;grid-row:1}
#tdur{grid-column:4;grid-row:1;font-size:11.5px;min-width:34px}
.modes{grid-column:1/4;grid-row:2}
.modes button{flex:1;padding:8px 0}
#speed{grid-column:4;grid-row:2;justify-self:end}
main{padding:18px 14px 80px}
h1{font-size:16px}
.meta{margin-bottom:12px}
.line{grid-template-columns:42px 1fr auto;gap:8px;padding:10px 6px}
.side{padding-top:2px}
.en{font-size:16px;line-height:1.55}
.zh{font-size:14px;margin-top:4px}
.act{gap:0}
.act button{width:28px;height:28px}
.tip{display:none}
}
</style>
</head>
<body data-mode="en">
<header>
<div class="bar">
<button id="play" aria-label="播放">▶</button>
<span class="tm" id="tcur">00:00</span>
<div class="progress" id="progress" role="slider" tabindex="0"
aria-label="播放进度" aria-valuemin="0" aria-valuemax="100">
<div class="track"><div id="fill"></div><div id="thumb"></div></div>
</div>
<span class="tm" id="tdur">__DUR__</span>
<select id="speed">
<option value="0.6">0.6×</option><option value="0.75">0.75×</option>
<option value="0.9">0.9×</option><option value="1" selected>1.0×</option>
<option value="1.15">1.15×</option><option value="1.3">1.3×</option>
</select>
<div class="modes">
<button data-mode="blind">盲听</button>
<button data-mode="en" class="on">英文</button>
<button data-mode="both">双语</button>
</div>
</div>
</header>
<div class="warn" id="warn">音频加载失败：请确认音频文件与 index.html 在同一个文件夹，或改用手机版单文件。</div>
<main>
<h1>__TITLE__</h1>
<div class="meta">__META__</div>
<div id="list">__ROWS__</div>
</main>
<div class="tip">
<kbd>空格</kbd> 播放/暂停 &nbsp; <kbd>↑</kbd><kbd>↓</kbd> 上下句 &nbsp;
<kbd>←</kbd><kbd>→</kbd> 快退/快进 5 秒 &nbsp;
<kbd>L</kbd> 循环 &nbsp; <kbd>1</kbd><kbd>2</kbd><kbd>3</kbd> 切换模式 &nbsp;
点句子播放 · 拖动进度条定位 · ⟳ 循环 · 中 显示译文
</div>
<audio id="audio" src="__AUDIO__" preload="metadata" playsinline></audio>
<script>
(function(){
var audio=document.getElementById('audio');
var lines=Array.prototype.slice.call(document.querySelectorAll('.line'));
var fill=document.getElementById('fill');
var thumb=document.getElementById('thumb');
var tcur=document.getElementById('tcur');
var tdur=document.getElementById('tdur');
var playBtn=document.getElementById('play');
var progress=document.getElementById('progress');
var warn=document.getElementById('warn');
var cur=-1,stopAt=null,loopIdx=-1;
var dur=0,shown=0,dragging=false,dragP=0;
var lastC=-1,lastPerf=0,lastSeek=0,curTxt='',lastTick=0;
var seekTarget=-1,seekStamp=0,seekBroken=false,seekWarned=false,warnTimer=0;

function showWarn(msg,sticky){
warn.textContent=msg;
warn.style.display='block';
clearTimeout(warnTimer);
if(!sticky)warnTimer=setTimeout(function(){warn.style.display='none'},12000);
}
/* 浏览器只有在 seekable 区间非空时才能跳转；
   服务器不支持 Range 请求时该区间为 0-0，赋值 currentTime 会被静默丢弃。 */
function seekableOK(){
try{
var s=audio.seekable;
if(!s||!s.length)return false;
return (s.end(s.length-1)-s.start(0))>1;
}catch(e){return false}
}

function S(i){return parseFloat(lines[i].getAttribute('data-s'))||0}
function E(i){return parseFloat(lines[i].getAttribute('data-e'))||0}
function pad(n){return n<10?'0'+n:''+n}
function fmt(t,withH){
t=Math.max(0,Math.floor(t||0));
var hh=Math.floor(t/3600),mm=Math.floor((t%3600)/60),ss=t%60;
return withH?hh+':'+pad(mm)+':'+pad(ss):pad(mm)+':'+pad(ss)}

function syncDur(){
var d=audio.duration;
dur=(d&&isFinite(d)&&d>0)?d:0;
tdur.textContent=dur?fmt(dur,dur>=3600):'--:--';
paint();
if(dur>0)setTimeout(checkSeekable,400);
}

function checkSeekable(){
if(!dur)return;
if(seekableOK()){seekBroken=false;return}
if(seekBroken)return;
seekBroken=true;
showWarn('这个打开方式不支持音频跳转（在线预览常见），拖动进度条会弹回起点。把 index.html 和 audio.m4a 放在同一文件夹，用浏览器直接打开本地文件即可。');
}
audio.addEventListener('loadedmetadata',syncDur);
audio.addEventListener('durationchange',syncDur);
if(audio.readyState>=1)syncDur();

function markActive(i){
lines.forEach(function(el,k){el.classList.toggle('active',k===i)});
var el=lines[i];
if(el&&el.scrollIntoView)try{el.scrollIntoView({block:'center',behavior:'smooth'})}catch(e){}
}
function markLoop(i){
loopIdx=i;
lines.forEach(function(el,k){el.classList.toggle('looping',k===i)});
}
function playLine(i,loop){
if(i<0||i>=lines.length)return;
cur=i;stopAt=E(i);markLoop(loop?i:-1);markActive(i);
var go=function(){
var t=S(i);
if(!seekBroken){seekTarget=t;seekStamp=performance.now()}
try{audio.currentTime=t}catch(e){}
if(dur&&!seekBroken)shown=Math.min(1,Math.max(0,t/dur));
lastC=t;lastPerf=performance.now();
audio.play().catch(function(){});
};
if(audio.readyState>=1)go();
else audio.addEventListener('loadedmetadata',go,{once:true});
}

function lineAt(t){
var lo=0,hi=lines.length-1,ans=-1;
while(lo<=hi){var m=(lo+hi)>>1;if(S(m)<=t){ans=m;lo=m+1}else hi=m-1}
return ans;
}

/* 跳转是否已落定。未落定期间保持目标位置，避免异步 seek 把进度条拽回去。 */
function seekHold(){
if(seekTarget<0)return -1;
if(Math.abs((audio.currentTime||0)-seekTarget)<0.4){seekTarget=-1;return -1}
if(performance.now()-seekStamp>2500){
seekTarget=-1;
if(!seekWarned){
seekWarned=true;
showWarn('跳转没有生效：当前打开方式可能不支持音频定位。若是在线预览里打开的，请改用本地浏览器打开 index.html。');
}
return -1;
}
return Math.min(1,Math.max(0,seekTarget/dur));
}

/* 播放位置：优先用真实 currentTime，采样稀疏时按播放速率外推，
   再对显示值做指数平滑，避免进度条一跳一跳。 */
function targetP(){
if(dragging)return dragP;
if(!dur)return 0;
var hold=seekHold();
if(hold>=0)return hold;
var c=audio.currentTime||0,now=performance.now();
if(c!==lastC){lastC=c;lastPerf=now}
var p=c;
if(!audio.paused&&audio.readyState>2&&lastPerf){
var gap=(now-lastPerf)/1000*(audio.playbackRate||1);
if(gap>0)p+=Math.min(gap,0.3);
}
return Math.min(1,Math.max(0,p/dur));
}

function paint(){
if(dragging)shown=dragP;
if(!(shown>=0))shown=0;
if(shown>1)shown=1;
fill.style.transform='scaleX('+shown.toFixed(5)+')';
var w=progress.clientWidth||0;
thumb.style.transform='translate3d('+(shown*w).toFixed(1)+'px,0,0)';
var c=dragging?dragP*dur:(seekTarget>=0?seekTarget:(audio.currentTime||0));
var txt=fmt(c,dur>=3600);
if(txt!==curTxt){curTxt=txt;tcur.textContent=txt}
}

function checkStop(){
if(dragging||stopAt===null)return;
if(audio.currentTime<stopAt-0.02)return;
if(loopIdx>=0&&loopIdx===cur){
try{audio.currentTime=S(cur)}catch(e){}
lastC=S(cur);lastPerf=performance.now();
}else{audio.pause();stopAt=null}
}

function tick(){
lastTick=performance.now();
checkStop();
var t=dragging?dragP:targetP();
if(dragging){shown=dragP}
else{
var snap=0.6/Math.max(dur,1);
if(Math.abs(t-shown)>snap)shown=t;
else shown+=(t-shown)*0.35;
}
paint();
requestAnimationFrame(tick);
}
tick();

lines.forEach(function(el,i){
el.addEventListener('click',function(e){
if(e.target.closest('.act'))return;
if(cur===i&&!audio.paused){audio.pause();stopAt=null;return}
playLine(i,false);
});
var bl=el.querySelector('.btn-loop');
if(bl)bl.addEventListener('click',function(e){
e.stopPropagation();
if(loopIdx===i){markLoop(-1);if(cur!==i)playLine(i,false)}
else playLine(i,true);
});
var bz=el.querySelector('.btn-zh');
if(bz)bz.addEventListener('click',function(e){
e.stopPropagation();
el.classList.toggle('reveal-zh');
});
});

playBtn.addEventListener('click',function(){
if(!audio.paused){audio.pause();return}
if(cur<0){playLine(0,false);return}
if(audio.currentTime>=E(cur)-0.05)playLine(cur,loopIdx===cur);
else audio.play().catch(function(){});
});
audio.addEventListener('play',function(){playBtn.textContent='❚❚'});
audio.addEventListener('pause',function(){playBtn.textContent='▶'});
audio.addEventListener('error',function(){
showWarn('音频加载失败：请确认 audio.m4a 与 index.html 在同一文件夹。',true);
});
audio.addEventListener('seeked',function(){
seekBroken=false;
if(seekTarget>=0&&Math.abs((audio.currentTime||0)-seekTarget)<0.4)seekTarget=-1;
});
/* 媒体后来变得可跳转时（如完整缓冲），恢复拖动能力 */
audio.addEventListener('progress',function(){
if(seekBroken&&seekableOK())seekBroken=false;
});
/* 兜底：动画帧被系统节流时，靠 timeupdate 保证句末仍能停住、进度仍会走 */
audio.addEventListener('timeupdate',function(){
checkStop();
if(!dragging&&performance.now()-lastTick>250){shown=targetP();paint()}
});

function posOf(e){
var r=progress.getBoundingClientRect();
if(!r.width)return 0;
return Math.min(1,Math.max(0,(e.clientX-r.left)/r.width));
}
function applySeek(p){
if(!dur)return;
if(loopIdx>=0)markLoop(-1);
stopAt=null;
var t=p*dur;
if(!seekBroken){seekTarget=t;seekStamp=performance.now()}
try{audio.currentTime=t}catch(e){}
lastC=t;lastPerf=performance.now();
}
progress.addEventListener('pointerdown',function(e){
if(e.pointerType==='mouse'&&e.button!==0)return;
if(!dur){showWarn('音频还没加载完成，稍等一下再拖动。');return}
if(seekBroken){
showWarn('这个打开方式不支持音频跳转（在线预览常见）。把 index.html 和 audio.m4a 放在同一文件夹，用浏览器直接打开本地文件即可。');
return;
}
e.preventDefault();
dragging=true;dragP=posOf(e);shown=dragP;
progress.classList.add('drag');
try{progress.setPointerCapture(e.pointerId)}catch(err){}
lastSeek=performance.now();
applySeek(dragP);
paint();
});
progress.addEventListener('pointermove',function(e){
if(!dragging)return;
dragP=posOf(e);
paint();
var now=performance.now();
if(now-lastSeek>70){lastSeek=now;applySeek(dragP)}
});
function endDrag(e){
if(!dragging)return;
dragging=false;progress.classList.remove('drag');
if(e&&e.type==='pointerup')dragP=posOf(e);
shown=dragP;
applySeek(dragP);
paint();
if(dur){var i=lineAt(dragP*dur);if(i>=0){cur=i;markActive(i)}}
}
progress.addEventListener('pointerup',endDrag);
progress.addEventListener('pointercancel',endDrag);

document.getElementById('speed').addEventListener('change',function(e){
audio.playbackRate=parseFloat(e.target.value);
});

function setMode(m){
document.body.setAttribute('data-mode',m);
Array.prototype.forEach.call(document.querySelectorAll('.modes button'),function(b){
b.classList.toggle('on',b.getAttribute('data-mode')===m);
});
try{localStorage.setItem('bilisub-mode',m)}catch(e){}
}
Array.prototype.forEach.call(document.querySelectorAll('.modes button'),function(b){
b.addEventListener('click',function(){setMode(b.getAttribute('data-mode'))});
});
try{var saved=localStorage.getItem('bilisub-mode');if(saved)setMode(saved)}catch(e){}

document.addEventListener('keydown',function(e){
var t=e.target.tagName;
if(t==='INPUT'||t==='SELECT'||t==='TEXTAREA')return;
var k=e.key;
if(k===' '){e.preventDefault();playBtn.click()}
else if(k==='ArrowDown'){e.preventDefault();playLine(Math.min(cur+1,lines.length-1),false)}
else if(k==='ArrowUp'){e.preventDefault();playLine(Math.max(cur-1,0),false)}
else if(k==='ArrowRight'){audio.currentTime+=5}
else if(k==='ArrowLeft'){audio.currentTime=Math.max(0,audio.currentTime-5)}
else if(k==='l'||k==='L'){if(cur>=0){if(loopIdx===cur)markLoop(-1);else playLine(cur,true)}}
else if(k==='1'){setMode('blind')}
else if(k==='2'){setMode('en')}
else if(k==='3'){setMode('both')}
});
})();
</script>
</body>
</html>
"""


def _srt_time(sec: float) -> str:
    sec = max(0.0, float(sec))
    h = int(sec // 3600)
    m = int((sec % 3600) // 60)
    s = sec % 60
    return f"{h:02d}:{m:02d}:{s:06.3f}".replace(".", ",")


def _mmss(sec: float) -> str:
    t = max(0, int(sec or 0))
    return f"{t // 60:02d}:{t % 60:02d}"


def _build_rows(sentences: list[dict]) -> str:
    """把句子直接渲染成 DOM，避免依赖 JS 生成——脚本被拦时内容仍可见。"""
    out: list[str] = []
    for i, s in enumerate(sentences):
        out.append(
            f'<div class="line" data-s="{float(s["start"]):.2f}"'
            f' data-e="{float(s["end"]):.2f}">'
            f'<div class="side"><span class="idx">{int(s["index"]):02d}</span>'
            f'<span class="ts">{_mmss(s["start"])}</span></div>'
            f'<div class="txt"><p class="en">{_esc_html(s["text"])}</p>'
            f'<p class="zh">{_esc_html(s.get("zh", ""))}</p>'
            f'<span class="ph">· · ·</span></div>'
            f'<div class="act">'
            f'<button class="btn-loop" aria-label="循环本句">⟳</button>'
            f'<button class="btn-zh" aria-label="显示译文">中</button>'
            f'</div></div>'
        )
    return "".join(out)


def _build_html(
    sentences: list[dict], title: str, audio_src: str, duration: float
) -> str:
    total = duration or (sentences[-1]["end"] if sentences else 0.0)
    meta = f"{len(sentences)} 句 · 时长 {int(total // 60)} 分 {int(total % 60)} 秒"
    tokens = {
        "__TITLE__": _esc_html(title),
        "__META__": _esc_html(meta),
        "__DUR__": _mmss(total),
        "__AUDIO__": audio_src,
        "__ROWS__": _build_rows(sentences),
    }
    pattern = re.compile("|".join(re.escape(k) for k in tokens))
    return pattern.sub(lambda m: tokens[m.group(0)], HTML_TMPL)


def render_html(
    sentences: list[dict],
    title: str,
    audio_name: str,
    out_html: Path,
    duration: float = 0.0,
) -> Path:
    html = _build_html(sentences, title, _esc_html(audio_name), duration)
    atomic_write_text(out_html, html, encoding="utf-8")
    return out_html


_MIME = {
    ".m4a": "audio/mp4",
    ".mp4": "audio/mp4",
    ".aac": "audio/aac",
    ".mp3": "audio/mpeg",
    ".webm": "audio/webm",
    ".opus": "audio/opus",
    ".wav": "audio/wav",
    ".ogg": "audio/ogg",
    ".flac": "audio/flac",
}


def render_phone(
    sentences: list[dict],
    title: str,
    audio_path: Path,
    out_html: Path,
    duration: float = 0.0,
) -> Path:
    """音频以 base64 流式内嵌，产出单个 HTML 文件，恒定低内存占用。"""
    audio_path = Path(audio_path)
    out_html = Path(out_html)
    out_html.parent.mkdir(parents=True, exist_ok=True)
    mime = _MIME.get(audio_path.suffix.lower(), "audio/mp4")
    sentinel = "__BILISUB_STREAMED_AUDIO_DATA__"
    shell_html = _build_html(sentences, title, sentinel, duration)
    prefix, suffix = shell_html.split(sentinel, 1)

    fd, tmp_name = tempfile.mkstemp(
        prefix=f".{out_html.name}.",
        suffix=".tmp",
        dir=str(out_html.parent),
    )
    tmp_path = Path(tmp_name)
    # 3 * 64 KiB = 192 KiB (exact multiple of 3 bytes so base64 chunks never emit mid-stream '=')
    chunk_bytes = 3 * 64 * 1024
    try:
        with os.fdopen(fd, "wb") as out_fh, audio_path.open("rb") as in_fh:
            out_fh.write(prefix.encode("utf-8"))
            out_fh.write(f"data:{mime};base64,".encode("ascii"))
            while True:
                chunk = in_fh.read(chunk_bytes)
                if not chunk:
                    break
                out_fh.write(base64.b64encode(chunk))
            out_fh.write(suffix.encode("utf-8"))
            out_fh.flush()
            os.fsync(out_fh.fileno())
        os.replace(tmp_path, out_html)
        return out_html
    except Exception:
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        raise


def _esc_html(s: str) -> str:
    return html.escape(str(s), quote=True)


def write_srt(sentences: list[dict], out_path: Path, bilingual: bool = True) -> Path:
    blocks = []
    for i, s in enumerate(sentences, 1):
        lines = [s["text"]]
        if bilingual and s.get("zh"):
            lines.append(s["zh"])
        blocks.append(
            f"{i}\n{_srt_time(s['start'])} --> {_srt_time(s['end'])}\n"
            + "\n".join(lines)
            + "\n"
        )
    atomic_write_text(out_path, "\n".join(blocks), encoding="utf-8")
    return out_path
