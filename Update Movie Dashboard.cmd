@echo off
rem Double-click this to get the latest movie dashboard. It must stay in the same folder as movie-dashboard.html.
rem It downloads the public copy from Github, so no account or sign-in is needed, and nothing is sent about you or your ratings.
rem Files it replaces are copied to the .backups folder first. It never deletes your other files.
title Movie dashboard updater
set "UPDATER=%~f0"
powershell.exe -NoProfile -Command "$t=[IO.File]::ReadAllText($env:UPDATER); & ([ScriptBlock]::Create($t.Substring($t.LastIndexOf('# PowerShell part'))))" & echo. & pause & exit /b

# PowerShell part
$ErrorActionPreference='Stop'
$source='https://github.com/danktanklord/movie-dashboard/archive/HEAD.zip'
$root=[IO.Path]::GetDirectoryName($env:UPDATER).TrimEnd('\')
function Stop-With($text){ throw (New-Object InvalidOperationException $text) }
function Test-Same($a,$b){ $a.Length -eq $b.Length -and [Convert]::ToBase64String($a) -ceq [Convert]::ToBase64String($b) }

try{
  if(-not [IO.File]::Exists("$root\movie-dashboard.html")){ Stop-With "movie-dashboard.html is not next to this updater.`nIf you opened this from inside the ZIP, unzip it first. Otherwise put this file back in the movie dashboard folder." }
  if([IO.File]::Exists("$([IO.Path]::GetDirectoryName($root))\movie-project-dashboard\sync-github.ps1")){ Stop-With "This is the original project's upload folder, so there is nothing to update. This file is for downloaded copies." }

  Write-Host 'Checking Github for the latest version...'
  [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $web=New-Object Net.WebClient; $web.Headers['User-Agent']='movie-dashboard-updater/1.0'
  try{ $data=$web.DownloadData($source) }catch{ Stop-With "Could not download the update. Check your internet connection and try again.`nDetails: $($_.Exception.GetBaseException().Message)" }

  # Read the whole download and check it before touching anything.
  Add-Type -AssemblyName System.IO.Compression
  $new=[ordered]@{}
  try{
    $zip=New-Object IO.Compression.ZipArchive (New-Object IO.MemoryStream (,$data))
    foreach($e in $zip.Entries){
      $rel=$e.FullName.Substring($e.FullName.IndexOf('/')+1).Replace('/','\')   # drop the outer folder that Github adds
      if(-not $rel -or $rel.EndsWith('\')){ continue }
      if($rel -match '(^|\\)\.\.(\\|$)|:|^\\' -or $rel -match '^\.backups\\'){ throw "unexpected file name $rel" }
      $m=New-Object IO.MemoryStream; $s=$e.Open(); $s.CopyTo($m); $s.Dispose(); $new[$rel]=$m.ToArray()
    }
  }catch{ Stop-With "The download was damaged, so nothing was changed. Try again in a minute.`nDetails: $($_.Exception.GetBaseException().Message)" }
  $page=if($new.Contains('movie-dashboard.html')){ [Text.Encoding]::UTF8.GetString($new['movie-dashboard.html']) }else{ '' }
  if(-not ($page.Contains('const F=[') -and $page.Contains('</script>'))){ Stop-With 'The download does not contain a complete movie dashboard, so nothing was changed.' }

  $change=@($new.Keys | Where-Object { -not [IO.File]::Exists("$root\$_") -or -not (Test-Same ([IO.File]::ReadAllBytes("$root\$_")) $new[$_]) })
  if(-not $change.Count){ Write-Host 'You already have the latest version.' -ForegroundColor Green; return }

  # Back up first. If anything goes wrong while replacing, put everything back.
  $old=@($change | Where-Object { [IO.File]::Exists("$root\$_") }); $save="$root\.backups\$(Get-Date -Format 'yyyy-MM-dd_HH-mm-ss')"
  try{ foreach($f in $old){ $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$save\$f")); [IO.File]::Copy("$root\$f","$save\$f",$true) } }
  catch{ Stop-With "Could not make a backup in this folder, so nothing was changed.`nDetails: $($_.Exception.GetBaseException().Message)" }
  $done=@()
  try{ foreach($f in $change){ $null=[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$root\$f")); $done+=$f; [IO.File]::WriteAllBytes("$root\$f",$new[$f]) } }
  catch{
    $why=$_.Exception.GetBaseException().Message; $stuck=@()
    foreach($f in $done){ try{ if($old -contains $f){ if(-not (Test-Same ([IO.File]::ReadAllBytes("$root\$f")) ([IO.File]::ReadAllBytes("$save\$f")))){ [IO.File]::Copy("$save\$f","$root\$f",$true) } }else{ [IO.File]::Delete("$root\$f") } }catch{ $stuck+=$f } }
    if($stuck.Count){ Stop-With "The update failed and these files could not be put back: $($stuck -join ', ')`nYour old copies are in $save`nDetails: $why" }
    Stop-With "The update could not replace a file, so your old version was put back.`nDetails: $why"
  }

  Write-Host "Updated $($change.Count) file$(if($change.Count -ne 1){'s'}):" -ForegroundColor Green
  $change | ForEach-Object { Write-Host "  $_" }
  Write-Host "`nRefresh the movie dashboard in your browser to see the new version.`nYour ratings, favourites and lists are saved in your browser, so they stay as they are."
  if($old.Count){ Write-Host "Your previous version is in $save" }
  # Keep the three newest backups. Only folders this updater named are ever removed.
  try{ [IO.Directory]::GetDirectories("$root\.backups") | Where-Object { [IO.Path]::GetFileName($_) -match '^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$' } | Sort-Object -Descending | Select-Object -Skip 3 | ForEach-Object { [IO.Directory]::Delete($_,$true) } }catch{}
}catch{
  if($_.Exception -is [InvalidOperationException]){ Write-Host $_.Exception.Message -ForegroundColor Yellow }else{ Write-Host "Something went wrong: $($_.Exception.Message)" -ForegroundColor Yellow }
}
