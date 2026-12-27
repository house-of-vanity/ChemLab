param([switch]$Cpu)
$root=$PSScriptRoot
$godot=Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine*" -Recurse -Filter '*win64.exe' | Where-Object Name -NotMatch 'console' | Select-Object -First 1 -ExpandProperty FullName
if(-not $godot){throw 'Godot not installed; winget install --id GodotEngine.GodotEngine --exact'}
$renderer='forward_plus'
if($Cpu){$renderer='gl_compatibility'}
& $godot --path "$root\game" --rendering-method $renderer
