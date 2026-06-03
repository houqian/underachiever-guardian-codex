# build_html.ps1
# 将 md/ 目录下所有 .md 文件转换为 html/ 目录下的 .html，
# 并同时把 knowledge_map.md 与 合集.md 转换为根目录下的 .html，
# 最后修补 mindmap.html 里 markmap 嵌入的内部链接，让所有跳转都指向 html 版本。
#
# 渲染方式：浏览器端 marked.js + github-markdown-css，CDN 引入，无需本地安装任何包。
#
# 用法：powershell.exe -ExecutionPolicy Bypass -File .\build_html.ps1

$ErrorActionPreference = 'Stop'
$ws = Split-Path -Parent $MyInvocation.MyCommand.Path
$mdDir   = Join-Path $ws 'md'
$htmlDir = Join-Path $ws 'html'

if (-not (Test-Path $mdDir)) { throw "md/ 目录不存在: $mdDir" }
if (-not (Test-Path $htmlDir)) { New-Item -ItemType Directory -Path $htmlDir | Out-Null }

$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

# ---------- 通用：HTML 模板（占位符：__TITLE__、__MD_CONTENT__、__NAV__、__FOOTER_BACK__、__TOC_ATTR__）----------
$template = @'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>__TITLE__</title>
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/github-markdown-css@5/github-markdown-light.min.css">
<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/highlight.js@11/styles/github.min.css">
<style>
:root { color-scheme: light; }
body { margin: 0; background: #fafafa; font-family: -apple-system, "Segoe UI", "Microsoft YaHei", "PingFang SC", sans-serif; }
.wrap { max-width: 880px; margin: 0 auto; padding: 0 16px 64px; }
.topbar { position: sticky; top: 0; z-index: 10; background: rgba(255,255,255,0.95); backdrop-filter: blur(8px);
          margin: 0 -16px; padding: 12px 24px; border-bottom: 1px solid #eee; font-size: 13px; }
.topbar a { color: #2563eb; text-decoration: none; margin-right: 16px; }
.topbar a:hover { text-decoration: underline; }
.topbar .sep { color: #ccc; margin-right: 16px; }
.topbar .tocBtn { float: right; cursor: pointer; color: #6b7280; user-select: none; display: none; }
body[data-toc="on"] .topbar .tocBtn { display: inline; }
.topbar .tocBtn:hover { color: #1f2937; }
.markdown-body { padding: 32px 24px; background: white; border: 1px solid #eee; border-radius: 8px; margin-top: 16px; }
@media (max-width: 767px) { .markdown-body { padding: 18px; font-size: 15px; } }
.markdown-body h1:first-child { margin-top: 0; }
.markdown-body blockquote { color: #57606a; }
.markdown-body code, .markdown-body pre { font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; }
.markdown-body :target { background-color: #fff8c5; padding-left: 8px; border-radius: 4px; }
.footer { margin-top: 24px; padding: 16px; text-align: center; color: #999; font-size: 12px; }
.footer a { color: #2563eb; text-decoration: none; }
.mermaid { background: #fff; padding: 12px; border-radius: 6px; }

/* ===== TOC 侧边栏 ===== */
#tocSidebar {
  position: fixed; top: 56px; right: 16px; width: 280px;
  max-height: calc(100vh - 80px); overflow-y: auto;
  background: white; border: 1px solid #e5e7eb; border-radius: 8px;
  padding: 14px 16px; font-size: 12px; line-height: 1.55;
  box-shadow: 0 4px 16px rgba(0,0,0,0.08);
  z-index: 8; display: none;
}
body[data-toc="on"] #tocSidebar.open { display: block; }
#tocSidebar .toc-title { font-weight: 600; font-size: 13px; color: #111; margin-bottom: 6px; display: flex; justify-content: space-between; }
#tocSidebar .toc-title .toc-search { display:none; }
#tocSidebar input.toc-q { width: 100%; padding: 4px 6px; margin-bottom: 8px; border: 1px solid #ddd; border-radius: 4px; font-size: 12px; }
#tocSidebar a { color: #374151; text-decoration: none; display: block; padding: 2px 4px; border-radius: 3px; }
#tocSidebar a:hover { background: #f3f4f6; color: #2563eb; }
#tocSidebar a.lvl-2 { font-weight: 700; color: #111; margin-top: 10px; }
#tocSidebar a.lvl-3 { padding-left: 14px; font-weight: 500; color: #1f2937; }
#tocSidebar a.lvl-4 { padding-left: 28px; font-size: 11px; color: #4b5563; }
#tocSidebar a.active { background: #eef2ff; color: #2563eb; }
#tocSidebar a.hidden { display: none; }
.toc-toggle-handle {
  position: fixed; top: 56px; right: 16px; z-index: 9;
  background: #1f2937; color: white; padding: 6px 10px;
  border-radius: 16px; font-size: 12px; cursor: pointer;
  box-shadow: 0 2px 8px rgba(0,0,0,0.15); user-select: none;
  display: none;
}
body[data-toc="on"] .toc-toggle-handle { display: block; }
body[data-toc="on"] #tocSidebar.open ~ .toc-toggle-handle { display: none; }
@media (max-width: 1100px) {
  #tocSidebar { width: 240px; }
}
@media (max-width: 800px) {
  #tocSidebar { right: 8px; width: 220px; top: 80px; }
}
</style>
</head>
<body data-toc="__TOC_ATTR__">
<div class="wrap">
  <div class="topbar">__NAV__<span class="tocBtn" id="tocBtn">☰ 目录</span></div>
  <article class="markdown-body" id="content">正在渲染…</article>
  <div class="footer">学渣守护者笔记 · __FOOTER_BACK__</div>
</div>

<nav id="tocSidebar" class="open">
  <div class="toc-title">目录 <span id="tocClose" style="cursor:pointer;color:#9ca3af">×</span></div>
  <input class="toc-q" type="search" placeholder="筛选标题…">
  <div id="tocList"></div>
</nav>
<div class="toc-toggle-handle" id="tocHandle">☰ 目录</div>

<script id="md-source" type="text/markdown">__MD_CONTENT__</script>
<script src="https://cdn.jsdelivr.net/npm/marked@12/marked.min.js"></script>
<script src="https://cdn.jsdelivr.net/npm/mermaid@10/dist/mermaid.min.js"></script>
<script>
(function () {
  const raw = document.getElementById('md-source').textContent;
  // 自定义渲染：把 ```mermaid ... ``` 渲染成 <div class="mermaid">
  const renderer = new marked.Renderer();
  const origCode = renderer.code.bind(renderer);
  renderer.code = function(code, lang) {
    if (lang === 'mermaid') {
      return '<div class="mermaid">' + code + '</div>';
    }
    return origCode(code, lang);
  };
  marked.setOptions({ gfm: true, breaks: false, renderer: renderer });
  const contentEl = document.getElementById('content');
  contentEl.innerHTML = marked.parse(raw);

  // 标题
  const titleMatch = raw.match(/^#\s+(.+)\s*$/m);
  if (titleMatch) { document.title = titleMatch[1]; }

  // 段内链接：md/xxx.md / ../md/xxx.md → html 版
  contentEl.querySelectorAll('a[href]').forEach(a => {
    const h = a.getAttribute('href');
    if (!h) return;
    if (h.startsWith('../md/') && h.endsWith('.md')) {
      a.setAttribute('href', '../html/' + h.slice(6, -3) + '.html');
    } else if (h.startsWith('md/') && h.endsWith('.md')) {
      a.setAttribute('href', 'html/' + h.slice(3, -3) + '.html');
    }
  });

  // 启动 mermaid
  if (window.mermaid) {
    mermaid.initialize({ startOnLoad: false, theme: 'default', securityLevel: 'loose' });
    mermaid.run({ querySelector: '.mermaid' }).catch(err => console.warn('mermaid render error:', err));
  }

  // ===== 构建 TOC（仅当 body[data-toc="on"]）=====
  if (document.body.dataset.toc === 'on') {
    const list = document.getElementById('tocList');
    const headings = contentEl.querySelectorAll('h2, h3, h4');
    let idx = 0;
    headings.forEach(h => {
      if (!h.id) { h.id = 'h-' + (++idx); }
      const lvl = parseInt(h.tagName[1]);
      const a = document.createElement('a');
      a.href = '#' + h.id;
      a.className = 'lvl-' + lvl;
      a.textContent = h.textContent.trim();
      a.dataset.txt = a.textContent.toLowerCase();
      list.appendChild(a);
    });

    // 搜索
    document.querySelector('.toc-q').addEventListener('input', e => {
      const q = e.target.value.trim().toLowerCase();
      list.querySelectorAll('a').forEach(a => {
        a.classList.toggle('hidden', q !== '' && !a.dataset.txt.includes(q));
      });
    });

    // 开关
    const sidebar = document.getElementById('tocSidebar');
    const btn = document.getElementById('tocBtn');
    const handle = document.getElementById('tocHandle');
    const closeBtn = document.getElementById('tocClose');
    btn.onclick = () => sidebar.classList.toggle('open');
    handle.onclick = () => sidebar.classList.add('open');
    closeBtn.onclick = () => sidebar.classList.remove('open');

    // 在小屏幕默认折叠
    if (window.matchMedia('(max-width: 1100px)').matches) {
      sidebar.classList.remove('open');
    }

    // 滚动联动：当前可见标题高亮
    const items = Array.from(list.querySelectorAll('a'));
    const idToItem = Object.fromEntries(items.map(a => [a.getAttribute('href').slice(1), a]));
    const observer = new IntersectionObserver(entries => {
      entries.forEach(en => {
        const a = idToItem[en.target.id];
        if (!a) return;
        if (en.isIntersecting) {
          items.forEach(x => x.classList.remove('active'));
          a.classList.add('active');
          a.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
        }
      });
    }, { rootMargin: '-40% 0px -55% 0px', threshold: 0 });
    headings.forEach(h => observer.observe(h));
  }
})();
</script>
</body>
</html>
'@

# ---------- 工具函数 ----------
function New-Html {
    param(
        [Parameter(Mandatory)][string]$Md,
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Nav,
        [Parameter(Mandatory)][string]$FooterBack,
        [bool]$EnableToc = $false
    )
    # 转义 </script>
    $safeMd = $Md -replace '</script', '<\/script'
    $titleEscaped = ($Title -replace '<','&lt;') -replace '>','&gt;'
    if ($EnableToc) { $tocAttr = 'on' } else { $tocAttr = 'off' }

    $out = $template
    $out = $out.Replace('__TITLE__', $titleEscaped)
    $out = $out.Replace('__NAV__', $Nav)
    $out = $out.Replace('__FOOTER_BACK__', $FooterBack)
    $out = $out.Replace('__TOC_ATTR__', $tocAttr)
    $out = $out.Replace('__MD_CONTENT__', $safeMd)
    return $out
}

function Get-FirstH1 {
    param([string]$Md, [string]$Fallback)
    $m = [regex]::Match($Md, '^# (.+)$', 'Multiline')
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return $Fallback
}

# 顶级文档导航（位于工作目录根）
$navTop = @'
<a href="concept_map.html">概念图</a>
<a href="mindmap.html">思维导图</a>
<a href="knowledge_map.html">知识地图</a>
<span class="sep">|</span>
<a href="合集.html">合集</a>
'@.Trim()

# 文章页导航（位于 html/ 子目录）
$navArticle = @'
<a href="../concept_map.html">← 概念图</a>
<a href="../mindmap.html">思维导图</a>
<a href="../knowledge_map.html">知识地图</a>
<span class="sep">|</span>
<a href="../合集.html">合集</a>
'@.Trim()

# ---------- Part 1: 转换 md/*.md → html/*.html ----------
Write-Host "=== Part 1: 转换 md/*.md → html/*.html ===" -ForegroundColor Cyan
$files = Get-ChildItem -Path $mdDir -Filter *.md
$total = $files.Count
$idx = 0
foreach ($f in $files) {
    $idx++
    $md = [System.IO.File]::ReadAllText($f.FullName, $utf8NoBom)
    $title = Get-FirstH1 -Md $md -Fallback ([System.IO.Path]::GetFileNameWithoutExtension($f.Name))
    $html = New-Html -Md $md -Title $title -Nav $navArticle -FooterBack '<a href="../concept_map.html">返回概念图</a>' -EnableToc $true
    $outPath = Join-Path $htmlDir ([System.IO.Path]::GetFileNameWithoutExtension($f.Name) + '.html')
    [System.IO.File]::WriteAllText($outPath, $html, $utf8NoBom)
    if ($idx % 40 -eq 0 -or $idx -eq $total) { Write-Host ("  [{0}/{1}]" -f $idx, $total) }
}
$articleSize = (Get-ChildItem -Path $htmlDir -Filter *.html | Measure-Object -Property Length -Sum).Sum
Write-Host ("  完成：{0} 个文件，共 {1:N2} MB" -f $total, ($articleSize / 1MB))

# ---------- Part 2: knowledge_map.md → knowledge_map.html ----------
Write-Host ""
Write-Host "=== Part 2: knowledge_map.md → knowledge_map.html ===" -ForegroundColor Cyan
$kmPath = Join-Path $ws 'knowledge_map.md'
if (Test-Path $kmPath) {
    $kmMd = [System.IO.File]::ReadAllText($kmPath, $utf8NoBom)
    $kmHtml = New-Html -Md $kmMd -Title '知识地图 · 学渣守护者笔记' -Nav $navTop -FooterBack '<a href="concept_map.html">概念图</a>' -EnableToc $true
    $kmOut = Join-Path $ws 'knowledge_map.html'
    [System.IO.File]::WriteAllText($kmOut, $kmHtml, $utf8NoBom)
    Write-Host ("  完成：knowledge_map.html ({0:N0} bytes)" -f (Get-Item $kmOut).Length)
} else {
    Write-Host "  跳过：knowledge_map.md 不存在"
}

# ---------- Part 3: 合集.md → 合集.html ----------
Write-Host ""
Write-Host "=== Part 3: 合集.md → 合集.html ===" -ForegroundColor Cyan
$colPath = Join-Path $ws '合集.md'
if (Test-Path $colPath) {
    $colMd = [System.IO.File]::ReadAllText($colPath, $utf8NoBom)
    $colHtml = New-Html -Md $colMd -Title '合集 · 学渣守护者笔记' -Nav $navTop -FooterBack '<a href="concept_map.html">概念图</a>' -EnableToc $true
    $colOut = Join-Path $ws '合集.html'
    [System.IO.File]::WriteAllText($colOut, $colHtml, $utf8NoBom)
    Write-Host ("  完成：合集.html ({0:N2} MB)" -f ((Get-Item $colOut).Length / 1MB))
} else {
    Write-Host "  跳过：合集.md 不存在"
}

# ---------- Part 3.5: README.md → README.html ----------
Write-Host ""
Write-Host "=== Part 3.5: README.md → README.html ===" -ForegroundColor Cyan
$readmePath = Join-Path $ws 'README.md'
if (Test-Path $readmePath) {
    $readmeMd = [System.IO.File]::ReadAllText($readmePath, $utf8NoBom)
    $readmeHtml = New-Html -Md $readmeMd -Title '使用说明 · 学渣守护者笔记体系' -Nav $navTop -FooterBack '<a href="concept_map.html">概念图</a>' -EnableToc $true
    $readmeOut = Join-Path $ws 'README.html'
    [System.IO.File]::WriteAllText($readmeOut, $readmeHtml, $utf8NoBom)
    Write-Host ("  完成：README.html ({0:N0} bytes)" -f (Get-Item $readmeOut).Length)
} else {
    Write-Host "  跳过：README.md 不存在"
}

# ---------- Part 4: 修补 mindmap.html ----------
Write-Host ""
Write-Host "=== Part 4: 修补 mindmap.html 中的 md 链接 → html ===" -ForegroundColor Cyan
$mmPath = Join-Path $ws 'mindmap.html'
if (Test-Path $mmPath) {
    $mmText = [System.IO.File]::ReadAllText($mmPath, $utf8NoBom)
    # 替换 markdown 链接：](md/xxx.md) → ](html/xxx.html)
    $patched = [regex]::Replace($mmText, '\]\(md/([^)]+?)\.md\)', '](html/$1.html)')
    $count = ([regex]::Matches($mmText, '\]\(md/([^)]+?)\.md\)')).Count
    [System.IO.File]::WriteAllText($mmPath, $patched, $utf8NoBom)
    Write-Host ("  完成：替换了 {0} 条 md 链接" -f $count)
} else {
    Write-Host "  跳过：mindmap.html 不存在"
}

Write-Host ""
Write-Host "全部完成。" -ForegroundColor Green
