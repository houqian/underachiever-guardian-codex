$ErrorActionPreference = 'Stop'
$ws = "C:\Users\houqi\Desktop\SubBatch_2026-05-17-15-00-30_TXT"
$out = Join-Path $ws "合集.md"
$mdDir = Join-Path $ws "md"
$jsonPath = Join-Path $ws "_categories.json"

if (Test-Path $out) { Remove-Item $out -Force }

$config = Get-Content -Path $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json

$sb = [System.Text.StringBuilder]::new()
function Add-Line($s) { [void]$sb.AppendLine($s) }

# Header
Add-Line "# 学渣守护者笔记合集"
Add-Line ""
Add-Line "> 共 159 篇笔记，按主题多级分类整理。点击目录跳转，每篇正文末尾附原文链接。"
Add-Line ""

# TOC
Add-Line "## 目录"
Add-Line ""
foreach ($cat in $config.categories) {
    $l1Anchor = "cat-$($cat.id.ToLower())"
    Add-Line "- [$($cat.title)](#$l1Anchor)"
    foreach ($sub in $cat.subs) {
        $l2Anchor = "sub-$($sub.id.ToLower())"
        Add-Line "  - [$($sub.title)](#$l2Anchor)"
    }
}
Add-Line "- [跨类目交叉引用](#cross-refs)"
Add-Line "- [按发布日期索引](#date-index)"
Add-Line ""
Add-Line "---"
Add-Line ""

# Collect all entries for date index
$allEntries = @()

# Body
foreach ($cat in $config.categories) {
    $l1Anchor = "cat-$($cat.id.ToLower())"
    Add-Line "<a id=`"$l1Anchor`"></a>"
    Add-Line ""
    Add-Line "## $($cat.title)"
    Add-Line ""
    if ($cat.intro) {
        Add-Line "> $($cat.intro)"
        Add-Line ""
    }
    foreach ($sub in $cat.subs) {
        $l2Anchor = "sub-$($sub.id.ToLower())"
        Add-Line "<a id=`"$l2Anchor`"></a>"
        Add-Line ""
        Add-Line "### $($sub.title)"
        Add-Line ""
        foreach ($file in $sub.files) {
            $mdPath = Join-Path $mdDir $file
            if (-not (Test-Path -LiteralPath $mdPath)) {
                Write-Warning "MISSING: $file"
                continue
            }
            $content = Get-Content -LiteralPath $mdPath -Raw -Encoding UTF8
            $lines = $content -split "`r?`n"

            # Find first content line: skip blanks, leading H1, leading blockquote
            $startIdx = 0
            $seenH1 = $false
            for ($i = 0; $i -lt $lines.Length; $i++) {
                $l = $lines[$i].Trim()
                if ($l -eq '') { continue }
                if (-not $seenH1 -and $l.StartsWith('# ')) { $seenH1 = $true; continue }
                if ($l.StartsWith('>')) { continue }
                $startIdx = $i
                break
            }

            $bodyLines = $lines[$startIdx..($lines.Length - 1)]

            # Demote headings so they nest under the article H4.
            # H2 -> H5, H3 -> H6, H4+ -> H6 (cap). Skip lines inside code fences.
            $inFence = $false
            $shifted = New-Object System.Collections.Generic.List[string]
            foreach ($ln in $bodyLines) {
                $trim = $ln.TrimStart()
                if ($trim.StartsWith('```') -or $trim.StartsWith('~~~')) {
                    $inFence = -not $inFence
                    $shifted.Add($ln)
                    continue
                }
                if (-not $inFence) {
                    if ($ln -match '^(#{4,})(\s+.*)$') {
                        $shifted.Add('######' + $Matches[2])
                        continue
                    }
                    if ($ln -match '^###(\s+.*)$') {
                        $shifted.Add('######' + $Matches[1])
                        continue
                    }
                    if ($ln -match '^##(\s+.*)$') {
                        $shifted.Add('#####' + $Matches[1])
                        continue
                    }
                    if ($ln -match '^#(\s+.*)$') {
                        # stray H1 (shouldn't happen post-skip, but cap to H5)
                        $shifted.Add('#####' + $Matches[1])
                        continue
                    }
                }
                $shifted.Add($ln)
            }

            $body = ($shifted -join "`n").Trim()

            # Extract title and date from filename
            $m = [regex]::Match($file, '—(.+?)—【(\d{4}-\d{2}-\d{2})】')
            if ($m.Success) {
                $title = $m.Groups[1].Value.Trim()
                $date = $m.Groups[2].Value
            } else {
                $title = [System.IO.Path]::GetFileNameWithoutExtension($file)
                $date = ''
            }

            # Encode link target — keep the original filename, MD anchors handle URL encoding via the browser
            $linkPath = "md/$file"

            Add-Line "#### $title"
            Add-Line ""
            Add-Line "> $date · [↗ 原文]($linkPath)"
            Add-Line ""
            Add-Line $body
            Add-Line ""

            $allEntries += [pscustomobject]@{
                Title = $title
                Date = $date
                File = $file
                Category = $sub.id
            }
        }
    }
}

# Cross references
Add-Line "<a id=`"cross-refs`"></a>"
Add-Line ""
Add-Line "## 跨类目交叉引用"
Add-Line ""
Add-Line "> 部分文章主题横跨两个类目，归入主类目的同时在此列出关键交叉。"
Add-Line ""
foreach ($cr in $config.cross_refs) {
    $file = $cr.file
    $note = $cr.note
    $m = [regex]::Match($file, '—(.+?)—【(\d{4}-\d{2}-\d{2})】')
    if ($m.Success) { $title = $m.Groups[1].Value.Trim() } else { $title = $file }
    Add-Line "- [$title](md/$file) — $note"
}
Add-Line ""

# Date index
Add-Line "<a id=`"date-index`"></a>"
Add-Line ""
Add-Line "## 按发布日期索引"
Add-Line ""
Add-Line "> 全部 159 篇按发布日期升序排列。"
Add-Line ""
$sorted = $allEntries | Sort-Object Date, Title
foreach ($e in $sorted) {
    Add-Line "- $($e.Date) · [$($e.Title)](md/$($e.File)) `[$($e.Category)`]"
}
Add-Line ""

[System.IO.File]::WriteAllText($out, $sb.ToString(), [System.Text.UTF8Encoding]::new($false))
$size = (Get-Item $out).Length
Write-Host "合集.md 写入完成: $size bytes"
Write-Host "条目数: $($allEntries.Count)"
