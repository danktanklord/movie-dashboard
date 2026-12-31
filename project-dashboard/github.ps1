# Links a Github account and uploads this project to it, using Github's own command-line tool (gh). server.ps1 starts this when a button is clicked.
# It never reads or stores a password or sign-in token: gh keeps that. It only uploads after the page has shown the list and Upload was confirmed.
param(
  [Parameter(Mandatory=$true)][ValidateSet('status','link','review','create','fork','use','upload')][string]$Action,
  [string]$Repo,   # create: a name. use: owner/name
  [string]$Head,   # upload: the Github version that was reviewed
  [string]$Print   # upload: fingerprint of the exact changes that were reviewed
)
$ErrorActionPreference='Stop'; $utf8=New-Object Text.UTF8Encoding $false
# In the original project this page sits beside the Github folder. In a downloaded copy it sits inside it.
$root=if(Test-Path "$PSScriptRoot\sync-github.ps1"){ "$(Split-Path $PSScriptRoot)\movie-dashboard-github" }else{ Split-Path $PSScriptRoot }
$localFile="$PSScriptRoot\github-local.json"; $shared="$root\project-dashboard\github.json"

$s=[ordered]@{ view=''; text=''; installed=$false; login=''; target=''; base=''; upstream=''; review=$null; url=''; uploaded=''; at='' }
if(Test-Path $localFile){ try{ $old=[IO.File]::ReadAllText($localFile,$utf8)|ConvertFrom-Json; foreach($k in @($s.Keys)){ if($null -ne $old.$k){ $s[$k]=$old.$k } } }catch{} }
function Save-State{
  $s.at=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz'); $t="$localFile.tmp"; [IO.File]::WriteAllText($t,(ConvertTo-Json -InputObject $s -Depth 8),$utf8)
  for($i=0;;$i++){ try{ if(Test-Path $localFile){ [IO.File]::Replace($t,$localFile,[NullString]::Value) }else{ [IO.File]::Move($t,$localFile) }; return }catch{ if($i -ge 20){ throw }; Start-Sleep -Milliseconds 50 } }
}
function Show-View($view,$text){ $s.view=$view; $s.text=$text; Save-State }
function Stop-With($text){ throw (New-Object InvalidOperationException $text) }

function Find-Gh{
  $c=Get-Command gh -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1; if($c){ return $c.Source }
  $p="$env:ProgramFiles\GitHub CLI\gh.exe"; if(Test-Path $p){ return $p }   # just installed, not in this window's PATH yet
}
function Invoke-Gh([string[]]$a){
  $i=New-Object Diagnostics.ProcessStartInfo; $i.FileName=$script:gh; $i.Arguments=($a | ForEach-Object { '"'+$_+'"' }) -join ' '
  $i.UseShellExecute=$false; $i.CreateNoWindow=$true; $i.RedirectStandardOutput=$true; $i.RedirectStandardError=$true; $i.StandardOutputEncoding=$utf8; $i.StandardErrorEncoding=$utf8; $i.EnvironmentVariables['GH_PROMPT_DISABLED']='1'
  $p=[Diagnostics.Process]::Start($i); $o=$p.StandardOutput.ReadToEndAsync(); $e=$p.StandardError.ReadToEndAsync()
  if(-not $p.WaitForExit(90000)){ $p.Kill(); Stop-With 'Github took too long to answer. Check your internet connection and try again.' }
  [pscustomobject]@{ ok=($p.ExitCode -eq 0); out=$o.Result; err=$e.Result.Trim() }
}
# Returns $null when Github says "not found". Any other failure stops with Github's own message.
function Get-Api($path){ $r=Invoke-Gh 'api',$path; if($r.ok){ return ($r.out|ConvertFrom-Json) }; if($r.err -match 'HTTP 404'){ return $null }; Stop-With "Github said: $($r.err)" }
function Get-Login{ $r=Invoke-Gh 'api','user'; if($r.ok){ return ($r.out|ConvertFrom-Json).login }; if($r.err -match 'HTTP 401|auth login'){ return '' }; Stop-With "Could not reach Github: $($r.err)" }

function Get-Files{
  if(-not (Test-Path "$root\movie-dashboard.html")){ Stop-With 'movie-dashboard.html was not found next to the project-dashboard folder. Put them back together and try again.' }
  $sha=[Security.Cryptography.SHA1]::Create(); $total=0
  foreach($f in Get-ChildItem $root -Recurse -File -Force){
    $rel=$f.FullName.Substring($root.TrimEnd('\').Length+1).Replace('\','/')
    if($rel -match '(^|/)\.[^/]*/' -or $rel -match '^project-dashboard/(activity|github-local)\.json$' -or $rel -match '\.tmp$'){ continue }  # hidden folders and this PC's own files
    $total+=$f.Length; if($total -gt 20MB){ Stop-With 'The project folder is over 20 MB, which is too big for this button. Look for large files that do not belong there.' }
    $b=[IO.File]::ReadAllBytes($f.FullName); $h=$utf8.GetBytes("blob $($b.Length)`0"); $all=New-Object byte[] ($h.Length+$b.Length); [Array]::Copy($h,$all,$h.Length); [Array]::Copy($b,0,$all,$h.Length,$b.Length)
    [pscustomobject]@{ path=$rel; bytes=$b; sha=([BitConverter]::ToString($sha.ComputeHash($all)) -replace '-').ToLower() }
  }
}
# Compares the folder with Github. Nothing is sent.
function Compare-Folder{
  $r=Get-Api "repos/$($s.target)"; if(-not $r){ $t=$s.target; $s.target=''; Stop-With "$t was not found on Github, or this account can't see it." }
  if(-not $r.permissions.push){ $t=$s.target; $s.target=''; Stop-With "This account can't upload to $t. Choose your own fork instead." }
  $branch=$r.default_branch; $ref=$null
  for($i=0;$i -lt 15 -and -not $ref;$i++){ if($i){ Start-Sleep 2 }; $ref=Get-Api "repos/$($s.target)/git/ref/heads/$branch" }  # a new fork takes a moment to fill
  if(-not $ref){ Stop-With "$($s.target) is still empty. If you just made it, wait a minute and try again. Otherwise add a README to it on Github first." }
  $tree=Get-Api "repos/$($s.target)/git/trees/$($ref.object.sha)?recursive=1"; if(-not $tree -or $tree.truncated){ Stop-With 'Github did not return the full file list, so nothing can be compared safely.' }
  $there=New-Object 'Collections.Generic.Dictionary[string,string]' ([StringComparer]::Ordinal); foreach($x in $tree.tree){ if($x.type -eq 'blob'){ $there[$x.path]=$x.sha } }
  $files=@(Get-Files); $new=@($files | Where-Object { -not $there.ContainsKey($_.path) }); $changed=@($files | Where-Object { $there.ContainsKey($_.path) -and $there[$_.path] -ne $_.sha })
  $mine=New-Object 'Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal); foreach($f in $files){ $null=$mine.Add($f.path) }
  $send=@($new)+@($changed); $warn=@()
  $private=@($send | Where-Object { $utf8.GetString($_.bytes) -match '[A-Za-z]:\\+Users\\+\w' } | ForEach-Object { $_.path })
  if($private.Count){ $warn+="These contain a folder path from a PC, which can show a Windows username: $($private -join ', ')." }
  if($s.base -and $s.base -ne "$($s.target)@$($ref.object.sha)" -and $s.base.StartsWith("$($s.target)@") -and $changed.Count){ $warn+='Something changed on Github since your last upload from here. Uploading replaces the files listed under Replaces with yours.' }
  $key=$s.target+'|'+$ref.object.sha+'|'+((@($send | ForEach-Object { $_.path+':'+$_.sha }) | Sort-Object) -join '|')
  $fp=([BitConverter]::ToString([Security.Cryptography.SHA1]::Create().ComputeHash($utf8.GetBytes($key))) -replace '-').ToLower()
  $script:send=$send; $script:branch=$branch
  $s.review=[ordered]@{ head=$ref.object.sha; print=$fp; added=@($new | ForEach-Object { $_.path }); changed=@($changed | ForEach-Object { $_.path }); kept=@($there.Keys | Where-Object { -not $mine.Contains($_) }).Count; warn=@($warn); public=(-not $r.private) }
}
function Show-Review{
  if(Test-Path "$PSScriptRoot\sync-github.ps1"){ $null=& "$PSScriptRoot\sync-github.ps1" }  # original project only: gather the latest changes into the clean folder. Stops here if it finds personal details.
  $s.url="https://github.com/$($s.target)"; Compare-Folder; if($script:send.Count){ Show-View 'review' '' }else{ Show-View 'done' 'Github already has your latest changes. Nothing to upload.' } }
function Find-Target{
  if($s.target){ return }
  if(-not $s.upstream){ return }
  if($s.upstream.Split('/')[0] -eq $s.login){ $s.target=$s.upstream; return }
  $r=Get-Api "repos/$($s.login)/$($s.upstream.Split('/')[1])"; if($r -and $r.fork -and ($r.parent.full_name -eq $s.upstream -or $r.source.full_name -eq $s.upstream)){ $s.target=$r.full_name }
}

try{
  if(Test-Path $shared){ $s.upstream=[string]([IO.File]::ReadAllText($shared,$utf8)|ConvertFrom-Json).upstream }else{ $s.upstream='' }
  if($s.upstream -and $s.upstream -notmatch '^[\w-][\w.-]*/[\w-][\w.-]*$'){ $s.upstream='' }
  $gh=Find-Gh; $s.installed=[bool]$gh
  if(-not $gh){ if($Action -eq 'status'){ $s.login=''; Save-State }else{ Show-View 'install' '' }; return }

  if($Action -eq 'link'){
    Show-View 'working' 'Finish signing in: follow the steps in the Github window that opened. Your browser will ask for the code it shows.'
    $p=Start-Process $gh -ArgumentList 'auth','login','--hostname','github.com','--git-protocol','https','--skip-ssh-key','--web' -PassThru
    if(-not $p.WaitForExit(900000)){ $p.Kill(); Stop-With 'Sign-in was not finished within 15 minutes. Try again when you are ready.' }
  }
  $before=$s.login; $s.login=[string](Get-Login)
  if($before -and $s.login -and $before -ne $s.login){ $s.target=''; $s.base=''; $s.uploaded='' }   # a different account: choose again
  if($Action -eq 'status'){ Save-State; return }
  if(-not $s.login){ Stop-With 'No Github account is linked yet. Choose Link Github and finish the steps in the window that opens.' }
  if($Action -eq 'link'){ Show-View 'linked' "Linked to Github as $($s.login)."; return }

  if($Action -eq 'create'){
    Show-View 'working' "Creating $Repo on Github"
    if(Get-Api "repos/$($s.login)/$Repo"){ Stop-With "You already have a repository called $Repo. Choose another name, or enter $($s.login)/$Repo as one you already have." }
    $r=Invoke-Gh 'repo','create',$Repo,'--public','--add-readme'; if(-not $r.ok){ Stop-With "Github said: $($r.err)" }
    $s.target="$($s.login)/$Repo"; if(-not $s.upstream){ $s.upstream=$s.target; [IO.File]::WriteAllText($shared,"{`n  `"upstream`": `"$($s.target)`"`n}`n",$utf8) }   # lets friends' copies find the original to fork
  }
  if($Action -eq 'fork'){
    if(-not $s.upstream){ Stop-With 'This copy does not say which project it came from. Fork it on Github, then enter your fork here.' }
    Show-View 'working' "Making your fork of $($s.upstream)"
    $r=Invoke-Gh 'repo','fork',$s.upstream,'--clone=false'; if(-not $r.ok){ Stop-With "Github said: $($r.err)" }
    $s.target=''; for($i=0;$i -lt 10 -and -not $s.target;$i++){ if($i){ Start-Sleep 2 }; Find-Target }
    if(-not $s.target){ Stop-With 'Your fork was made, but under a different name. Open it on Github, then enter it here as owner/name.' }
  }
  if($Action -eq 'use'){ $s.target=$Repo }
  if($Action -eq 'review'){ Show-View 'working' 'Gathering your latest changes and comparing them with Github'; Find-Target }
  if(-not $s.target){ Show-View 'choose' ''; return }

  if($Action -ne 'upload'){ Show-Review; return }
  Show-View 'working' "Uploading to $($s.target)"
  Compare-Folder
  if($s.review.head -ne $Head -or $s.review.print -ne $Print){ Show-View 'review' 'Something changed since you looked, so nothing was uploaded. Check the new list.'; return }
  $body=[ordered]@{ query='mutation($input:CreateCommitOnBranchInput!){createCommitOnBranch(input:$input){commit{oid}}}'; variables=@{ input=[ordered]@{
    branch=@{ repositoryNameWithOwner=$s.target; branchName=$script:branch }; expectedHeadOid=$Head; message=@{ headline='Update movie dashboard' }
    fileChanges=@{ additions=@($script:send | ForEach-Object { @{ path=$_.path; contents=[Convert]::ToBase64String($_.bytes) } }) } } } }
  $tmp=[IO.Path]::GetTempFileName()
  try{ [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $body -Depth 10 -Compress),$utf8); $r=Invoke-Gh 'api','graphql','--input',$tmp }finally{ Remove-Item $tmp }
  $oid=$null; if($r.ok){ $oid=($r.out|ConvertFrom-Json).data.createCommitOnBranch.commit.oid }
  if(-not $oid){ Stop-With "The upload did not go through. Github said: $($r.err)" }
  $n=$script:send.Count; $s.base="$($s.target)@$oid"; $s.review=$null; $s.uploaded=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz'); Show-View 'done' "Uploaded $n $(if($n -eq 1){'file'}else{'files'}) to $($s.target)."
}catch{ if($_.Exception -is [InvalidOperationException]){ Show-View 'error' $_.Exception.Message }else{ Show-View 'error' "Something went wrong: $($_.Exception.Message)" } }
