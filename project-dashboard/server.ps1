param([int]$Port=8765,[string]$Dir=$PSScriptRoot)
# Serves the project dashboard on this PC only (localhost). Files: index.html, state.json (written by Claude), answers.jsonl (written here from clicks).
$ErrorActionPreference='Stop'
$utf8=New-Object Text.UTF8Encoding $false
$origin="http://localhost:$Port"
function Read-Shared($p){
  if(-not (Test-Path $p)){ return '' }
  for($i=0;$i -lt 10;$i++){ try{ $f=New-Object IO.FileStream($p,'Open','Read','ReadWrite,Delete'); try{ return (New-Object IO.StreamReader($f,$utf8)).ReadToEnd() }finally{ $f.Dispose() } }catch{ Start-Sleep -Milliseconds 30 } }
  throw "cannot read $p"
}
$job=$null  # the one running github.ps1, if any
$l=New-Object Net.HttpListener; $l.Prefixes.Add("$origin/"); $l.Start()
"Project dashboard running at $origin"
while($l.IsListening){
  $c=$l.GetContext(); $q=$c.Request; $r=$c.Response; $code=200; $type='application/json; charset=utf-8'; $body='{}'
  try{
    $path=$q.Url.AbsolutePath
    if(-not $q.IsLocal){ $code=403 }  # this PC only
    elseif($q.HttpMethod -eq 'GET' -and $path -eq '/'){ $type='text/html; charset=utf-8'; $body=Read-Shared "$Dir\index.html" }
    elseif($q.HttpMethod -eq 'GET' -and $path -eq '/api/data'){
      $s=Read-Shared "$Dir\state.json"; if(-not $s){ $s='null' }
      $a=@((Read-Shared "$Dir\answers.jsonl") -split "`r?`n" | Where-Object { $_ }) -join ','
      $v=Read-Shared "$Dir\activity.json"; try{ if(-not $v -or -not ($v | ConvertFrom-Json)){ $v='null' } }catch{ $v='null' }
      $g=Read-Shared "$Dir\github-local.json"; try{ if(-not $g -or -not ($g | ConvertFrom-Json)){ $g='null' } }catch{ $g='null' }
      $body='{"state":'+$s+',"answers":['+$a+'],"activity":'+$v+',"gh":'+$g+',"ghBusy":'+$(if($job -and -not $job.HasExited){'true'}else{'false'})+'}'
    }
    elseif($q.HttpMethod -eq 'POST' -and $path -eq '/api/answer'){
      # Only this page may post: other websites can't set this header or this origin.
      if($q.Headers['X-Dash'] -ne '1' -or $q.Headers['Origin'] -ne $origin){ $code=403 }
      elseif($q.ContentLength64 -lt 1 -or $q.ContentLength64 -gt 8000){ $code=413 }
      else{
        $b=(New-Object IO.StreamReader($q.InputStream,$utf8)).ReadToEnd() | ConvertFrom-Json
        if(-not ($b.id -is [string]) -or $b.id -notmatch '^[\w-]{1,60}$'){ $code=400 }
        else{
          $row=[ordered]@{ id=$b.id; value=@($b.value | ForEach-Object { [string]$_ }); note=[string]$b.note; at=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz') }
          [IO.File]::AppendAllText("$Dir\answers.jsonl",(ConvertTo-Json -InputObject $row -Depth 4 -Compress)+"`n",$utf8)
        }
      }
    }
    elseif($q.HttpMethod -eq 'POST' -and $path -eq '/api/github'){
      # Same rule as above, and every value must match a strict pattern before it reaches a command.
      if($q.Headers['X-Dash'] -ne '1' -or $q.Headers['Origin'] -ne $origin){ $code=403 }
      elseif($q.ContentLength64 -lt 1 -or $q.ContentLength64 -gt 2000){ $code=413 }
      elseif($job -and -not $job.HasExited){ $code=409 }
      else{
        $b=(New-Object IO.StreamReader($q.InputStream,$utf8)).ReadToEnd() | ConvertFrom-Json; $act=[string]$b.action; $run=@('-NoProfile','-ExecutionPolicy','Bypass','-File',"`"$Dir\github.ps1`"",'-Action',$act)
        if($act -cnotmatch '\A(status|link|review|create|fork|use|upload)\z'){ $code=400 }
        elseif($act -eq 'create'){ if([string]$b.repo -match '\A\w[\w.-]{0,99}\z'){ $run+='-Repo',[string]$b.repo }else{ $code=400 } }
        elseif($act -eq 'use'){ if([string]$b.repo -match '\A\w[\w-]{0,38}/\w[\w.-]{0,99}\z'){ $run+='-Repo',[string]$b.repo }else{ $code=400 } }
        elseif($act -eq 'upload'){ if([string]$b.head -match '\A[0-9a-f]{40}\z' -and [string]$b.print -match '\A[0-9a-f]{40}\z'){ $run+='-Head',[string]$b.head,'-Print',[string]$b.print }else{ $code=400 } }
        if($code -eq 200){ $job=Start-Process powershell -ArgumentList $run -WindowStyle Hidden -PassThru; $null=$job.Handle }
      }
    }
    else{ $code=404 }
  }catch{ $code=500; "error: $($_.Exception.Message)" }
  try{
    $r.StatusCode=$code; $r.ContentType=$type; $r.Headers['Cache-Control']='no-store'; $r.Headers['X-Content-Type-Options']='nosniff'
    $bytes=$utf8.GetBytes($body); $r.ContentLength64=$bytes.Length; $r.OutputStream.Write($bytes,0,$bytes.Length); $r.Close()
  }catch{}
}
