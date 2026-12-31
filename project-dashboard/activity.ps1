# Run by a Claude hook before and after each command or edit. Records a short label for the dashboard's "Doing now" line.
# It saves only the description or file name, never the command itself or any output, and always lets Claude carry on.
try{
  $utf8=New-Object Text.UTF8Encoding $false
  $in=(New-Object IO.StreamReader([Console]::OpenStandardInput(),$utf8)).ReadToEnd() | ConvertFrom-Json
  $i=$in.tool_input; $n=[string]$in.tool_name
  $file=if($i.file_path){ Split-Path ([string]$i.file_path) -Leaf }else{ '' }
  $text=switch -Regex ($n){
    '^(PowerShell|Bash)$' { if($i.description){ [string]$i.description }else{ 'Running a command' }; break }
    '^Read$' { "Reading $file"; break }
    '^(Edit|NotebookEdit)$' { "Editing $file"; break }
    '^Write$' { "Writing $file"; break }
    '^(Grep|Glob)$' { 'Searching files'; break }
    '^WebSearch$' { 'Searching the web'; break }
    'Browser' { 'Using the browser'; break }
    default { 'Using ' + (($n -split '__')[-1] -replace '_',' ') }
  }
  if($text.Length -gt 160){ $text=$text.Substring(0,157)+'...' }
  $o=[ordered]@{ text=$text; running=($in.hook_event_name -eq 'PreToolUse'); at=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz') }
  # Events can overlap: take turns, and never let an older event replace a newer one.
  $o.order=[string][Diagnostics.Process]::GetCurrentProcess().StartTime.Ticks
  $file="$PSScriptRoot\activity.json"; $json=ConvertTo-Json -InputObject $o -Compress
  $m=New-Object Threading.Mutex $false,'MovieProjectActivity'; try{ $null=$m.WaitOne(3000) }catch{}
  try{
    foreach($try in 1..10){ try{
      $old=if(Test-Path $file){ [IO.File]::ReadAllText($file) }else{ '' }
      $was=0L; if($old -match '"order":"(\d+)"'){ $was=[long]$Matches[1] }
      if([long]$o.order -ge $was){ [IO.File]::WriteAllText($file,$json,$utf8) }
      break
    }catch{ Start-Sleep -Milliseconds 30 } }  # file briefly in use
  }finally{ try{ $m.ReleaseMutex() }catch{} }
}catch{}
exit 0
