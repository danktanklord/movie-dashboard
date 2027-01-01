param(
  [string]$Dir=$PSScriptRoot,
  [string]$Task,[string]$Steps,   # start a task: title, and steps separated by |
  [switch]$Next,                  # finish the current step, begin the next
  [double]$Part=-1,               # how far through the current step, 0 to 1
  [string]$Note,                  # what is happening right now
  [switch]$Done,                  # finish the task
  [ValidateSet('','working','waiting','done')][string]$Status='',
  [string]$Log,[string]$Area='Movie dashboard',  # add a change-log line
  [string]$Decide,[string]$Answer,               # move an answered question to the decision history
  [string]$Bg,[int]$BgDone=-1,[int]$BgTotal=0,[string]$BgNote,  # a background task: its name, how many parts are done of how many, and what it is doing
  [ValidateSet('','ok','bad')][string]$BgEnd='',                # the background task has ended
  [string]$Merge                  # path of a JSON file whose top-level fields replace those in state.json
)
# Claude runs this to update the project dashboard. Writes state.json in one step so the page never sees half a file.
$ErrorActionPreference='Stop'
$utf8=New-Object Text.UTF8Encoding $false; $file="$Dir\state.json"; $now=(Get-Date).ToString('yyyy-MM-ddTHH:mm:sszzz')
# Two updates at the same moment take turns, so neither is lost.
$turn=New-Object Threading.Mutex $false,'Local\MovieProjectDashboard'; try{ if(-not $turn.WaitOne(15000)){ throw 'the dashboard is busy' } }catch [Threading.AbandonedMutexException]{}
try{
$s=if(Test-Path $file){ [IO.File]::ReadAllText($file,$utf8)|ConvertFrom-Json }else{ [pscustomobject]@{} }
function Set-Field($o,$n,$v){ $o | Add-Member -NotePropertyName $n -NotePropertyValue $v -Force }
foreach($n in 'log','checks','questions','decisions'){ if($null -eq $s.$n){ Set-Field $s $n @() } }
if($Merge){ $m=[IO.File]::ReadAllText($Merge,$utf8)|ConvertFrom-Json; foreach($p in $m.PSObject.Properties){ Set-Field $s $p.Name $p.Value } }
if($Task){
  $i=0; $list=@($Steps.Split('|') | ForEach-Object { [pscustomobject]@{ t=$_.Trim(); s=$(if($i++ -eq 0){'now'}else{'todo'}) } })
  Set-Field $s 'task' ([pscustomobject]@{ title=$Task; started=$now; finished=$null; part=0; note=''; steps=$list }); Set-Field $s 'status' 'working'
}
if($Next){ $l=@($s.task.steps); for($k=0;$k -lt $l.Count;$k++){ if($l[$k].s -eq 'now'){ $l[$k].s='done'; if($k+1 -lt $l.Count){ $l[$k+1].s='now' }; break } }; $s.task.part=0; $s.task.note='' }
if($Part -ge 0){ $s.task.part=[Math]::Min(1,$Part) }
if($Note){ $s.task.note=$Note }
if($Done){ foreach($x in $s.task.steps){ $x.s='done' }; $s.task.part=0; $s.task.finished=$now; if(-not $Note){ $s.task.note='' }; Set-Field $s 'status' 'done' }
if($Status){ Set-Field $s 'status' $Status }
if($Log){ $s.log=@([pscustomobject]@{ at=$now; area=$Area; text=$Log })+@($s.log) }
if($Decide){
  $q=@($s.questions | Where-Object { $_.id -eq $Decide })[0]; if(-not $q){ throw "no question $Decide" }
  $s.decisions=@([pscustomobject]@{ at=$now; q=$q.text; a=$Answer })+@($s.decisions); $s.questions=@($s.questions | Where-Object { $_.id -ne $Decide })
}
if($Bg){
  $jobs=@($s.background | Where-Object { $_ }); $j=@($jobs | Where-Object { $_.title -eq $Bg })[0]
  if(-not $j -or ($j.ended -and -not $BgEnd)){ $jobs=@($jobs | Where-Object { $_.title -ne $Bg -and (-not $_.ended -or ((Get-Date)-[datetime]$_.ended).TotalMinutes -lt 10) }); $j=[pscustomobject]@{ title=$Bg; done=0; total=$BgTotal; note=''; started=$now; at=$now; ended=$null; ok=$null }; $jobs+=$j }
  if($BgTotal){ $j.total=$BgTotal }; if($BgDone -ge 0){ $j.done=$BgDone }; if($PSBoundParameters.ContainsKey('BgNote')){ $j.note=$BgNote }; $j.at=$now
  if($BgEnd){ $j.ended=$now; $j.ok=($BgEnd -eq 'ok'); if($j.ok){ $j.done=$j.total } }
  Set-Field $s 'background' @($jobs)
}
Set-Field $s 'updated' $now
$tmp="$file.tmp"; [IO.File]::WriteAllText($tmp,(ConvertTo-Json -InputObject $s -Depth 10),$utf8)
for($i=0;;$i++){ try{ if(Test-Path $file){ [IO.File]::Replace($tmp,$file,[NullString]::Value) }else{ [IO.File]::Move($tmp,$file) }; break }catch{ if($i -ge 20){ throw }; Start-Sleep -Milliseconds 50 } }
}finally{ $turn.ReleaseMutex(); $turn.Dispose() }
"updated $now"
