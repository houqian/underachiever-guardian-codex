# build_zip.ps1
# 把所有产物打包成 学渣守护者笔记体系.zip
# 用 System.IO.Compression.ZipFile 而非 Compress-Archive，
# 这样中文文件名保证 UTF-8 编码，跨平台解压不会乱码。

$ErrorActionPreference = 'Stop'
$ws = Split-Path -Parent $MyInvocation.MyCommand.Path
$zipName = '学渣守护者笔记体系.zip'
$zipPath = Join-Path $ws $zipName
$rootInZip = '学渣守护者笔记体系'   # zip 内的顶层文件夹名

if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$utf8 = [System.Text.Encoding]::UTF8
$archive = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create', $utf8)
try {
    function Add-FileToZip {
        param($SrcPath, $EntryName)
        # 用正斜杠作为 zip entry 路径分隔符
        $entry = $EntryName -replace '\\', '/'
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $archive, $SrcPath, $entry, [System.IO.Compression.CompressionLevel]::Optimal
        ) | Out-Null
    }

    function Add-DirToZip {
        param($SrcDir, $EntryPrefix, [string[]]$Extensions = @('.md','.html'))
        $count = 0
        Get-ChildItem -Path $SrcDir -File | Where-Object { $Extensions -contains $_.Extension.ToLower() } | ForEach-Object {
            Add-FileToZip -SrcPath $_.FullName -EntryName ("$EntryPrefix/" + $_.Name)
            $count++
        }
        Write-Host ("  + $EntryPrefix/ ({0} files)" -f $count)
    }

    # ---------- 顶层文件 ----------
    $topFiles = @(
        'README.md',
        'README.html',
        'concept_map.html',
        'concept_map.md',
        'mindmap.html',
        'mindmap.md',
        'knowledge_map.html',
        'knowledge_map.md',
        '合集.html',
        '合集.md',
        '_concepts.json',
        '_relations.json',
        '_categories.json',
        'build_html.ps1',
        'build_collection.ps1',
        'build_zip.ps1'
    )
    foreach ($f in $topFiles) {
        $p = Join-Path $ws $f
        if (Test-Path $p) {
            Add-FileToZip -SrcPath $p -EntryName "$rootInZip/$f"
            Write-Host "  + $f"
        } else {
            Write-Host "  !! skip (not found): $f" -ForegroundColor Yellow
        }
    }

    # ---------- 三个目录 ----------
    foreach ($d in @('md','html','summary')) {
        $src = Join-Path $ws $d
        if (Test-Path $src) {
            Add-DirToZip -SrcDir $src -EntryPrefix "$rootInZip/$d"
        } else {
            Write-Host "  !! skip (not found): $d/" -ForegroundColor Yellow
        }
    }

} finally {
    $archive.Dispose()
}

$size = (Get-Item $zipPath).Length
"`n========================================"
"完成：$zipName"
"路径：$zipPath"
"大小：{0:N0} bytes ({1:N2} MB)" -f $size, ($size / 1MB)
"========================================"
