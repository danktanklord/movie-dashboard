param([string]$Dir=$PSScriptRoot,[int]$Seen=-1)
# Claude runs this in the background. It ends when a new answer is clicked, which wakes Claude.
$f="$Dir\answers.jsonl"
function Get-Rows{ if(Test-Path $f){ try{ @([IO.File]::ReadAllLines($f) | Where-Object { $_ }) }catch{ $null } }else{ @() } }
if($Seen -lt 0){ $Seen=@(Get-Rows).Count }
while($true){ $r=@(Get-Rows); if($r.Count -gt $Seen){ Start-Sleep 2; $r=@(Get-Rows); "New answers from the project dashboard (total $($r.Count)):"; $r[$Seen..($r.Count-1)]; exit 0 }; Start-Sleep -Milliseconds 700 }
