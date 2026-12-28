<#
.SYNOPSIS
  Checks Ion's NuGet packages the way a new user meets them: the expected packages exist and are well formed, and games made
  from the templates build and pass their tests using only the packages.

.EXAMPLE
  pwsh build/check-packages.ps1 -Pack          Packs into artifacts/packages, then checks.
  pwsh build/check-packages.ps1 -Feed <folder> Checks packages packed earlier.

  Everything it installs goes into a temporary folder, removed at the end (-Keep leaves it).
#>
param(
    [string] $Feed = (Join-Path $PSScriptRoot '../artifacts/packages'),
    [switch] $Pack,
    [switch] $Keep
)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

function Invoke-Dotnet {
    & dotnet @args
    if ($LASTEXITCODE -ne 0) { throw "dotnet $args failed with exit code $LASTEXITCODE." }
}

if ($Pack) {
    if (Test-Path $Feed) { Get-ChildItem $Feed -File | Where-Object Extension -in '.nupkg', '.snupkg' | Remove-Item }
    # On CI, map source paths in the symbols to the repository. Only here: tests find their golden files by source path.
    $ci = if ($env:GITHUB_ACTIONS) { '-p:ContinuousIntegrationBuild=true' }
    Invoke-Dotnet pack (Join-Path $repo 'Ion.sln') -c Release -o $Feed @($ci)
}

$Feed = (Resolve-Path $Feed).Path

# --- The packages themselves -------------------------------------------------------------------------------------------
Add-Type -AssemblyName System.IO.Compression.FileSystem
$problems = [System.Collections.Generic.List[string]]::new()
$packages = foreach ($file in Get-ChildItem $Feed -Filter *.nupkg) {
    $zip = [System.IO.Compression.ZipFile]::OpenRead($file.FullName)
    try {
        $entry = $zip.Entries | Where-Object { $_.FullName -like '*.nuspec' -and $_.FullName -notlike '*/*' }
        $reader = [System.IO.StreamReader]::new($entry.Open())
        $metadata = ([xml] $reader.ReadToEnd()).package.metadata
        $reader.Dispose()
        [pscustomobject]@{
            Id        = $metadata.id
            Version   = $metadata.version
            Metadata  = $metadata
            Analyzers = @($zip.Entries.FullName | Where-Object { $_ -like 'analyzers/*.dll' } | ForEach-Object { Split-Path $_ -Leaf })
        }
    }
    finally { $zip.Dispose() }
}

$expected = Get-Content (Join-Path $PSScriptRoot 'packages.txt') | Where-Object { $_ }
foreach ($difference in Compare-Object @($expected) @($packages.Id)) {
    $problems.Add($(if ($difference.SideIndicator -eq '<=') { "$($difference.InputObject) was not packed." }
            else { "$($difference.InputObject) was packed but is not in build/packages.txt." }))
}

$versions = @($packages.Version | Sort-Object -Unique)
if ($versions.Count -ne 1) { $problems.Add("The packages have different versions: $($versions -join ', ').") }
$version = $versions[0]

foreach ($package in $packages) {
    $m = $package.Metadata
    if ($m.license.InnerText -ne 'MIT') { $problems.Add("$($package.Id) has no MIT licence expression.") }
    if (-not $m.readme) { $problems.Add("$($package.Id) has no readme.") }
    if (-not $m.icon) { $problems.Add("$($package.Id) has no icon.") }
    if (-not $m.repository.commit) { $problems.Add("$($package.Id) has no repository commit.") }
    if (-not $m.description -or $m.description -eq 'Package Description') { $problems.Add("$($package.Id) has no description.") }
}

# A generator in two packages runs twice in a game, and its output then fails to compile.
$owners = @{
    'Ion.Generators.dll'                       = 'Ion.Core'
    'Ion.Extensions.Scenes.Generators.dll'     = 'Ion.Extensions.Scenes'
    'Ion.Extensions.Networking.Generators.dll' = 'Ion.Extensions.Networking.Abstractions'
    'Ion.Extensions.Web.Generators.dll'        = 'Ion.Extensions.Web'
}
foreach ($generator in $owners.Keys) {
    $in = @($packages | Where-Object { $_.Analyzers -contains $generator } | ForEach-Object Id)
    if (($in -join ',') -ne $owners[$generator]) { $problems.Add("$generator should ship in $($owners[$generator]) only; found in: $($in -join ', ').") }
}

if ($problems.Count -gt 0) { throw "The packages are not right:`n  $($problems -join "`n  ")" }
Write-Host "$($packages.Count) packages, version $version."

# --- Games that use them ------------------------------------------------------------------------------------------------
# Outside the repository, so its Directory.Build files do not apply, with its own package cache, so an older package of the
# same version cannot hide a failure. Ion packages may only come from the feed.
$work = Join-Path ([System.IO.Path]::GetTempPath()) "ion-packages-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
New-Item -ItemType Directory $work | Out-Null
$previous = @{}
# No build servers left behind: they would keep files in the folder open.
$settings = @{ NUGET_PACKAGES = (Join-Path $work 'cache'); MSBUILDDISABLENODEREUSE = '1'; UseSharedCompilation = 'false' }
$failures = [System.Collections.Generic.List[string]]::new()
Push-Location $work
try {
    foreach ($name in $settings.Keys) {
        $previous[$name] = [Environment]::GetEnvironmentVariable($name)
        [Environment]::SetEnvironmentVariable($name, $settings[$name])
    }

    @"
<configuration>
  <packageSources>
    <clear />
    <add key="ion" value="$([System.Security.SecurityElement]::Escape($Feed))" />
    <add key="nuget.org" value="https://api.nuget.org/v3/index.json" />
  </packageSources>
  <packageSourceMapping>
    <packageSource key="ion"><package pattern="IonEngine" /><package pattern="Ion.*" /></packageSource>
    <packageSource key="nuget.org"><package pattern="*" /></packageSource>
  </packageSourceMapping>
</configuration>
"@ | Set-Content nuget.config

    $hive = Join-Path $work 'templates'
    Invoke-Dotnet new install "Ion.Templates@$version" --debug:custom-hive $hive
    Invoke-Dotnet tool install Ion.Tools --version $version --tool-path (Join-Path $work 'tools')

    # The ion tool writes the same game, against the same packages.
    & (Join-Path $work 'tools/ion') new 2d FromTool
    if ($LASTEXITCODE -ne 0) { throw 'ion new failed.' }
    if (-not (Select-String -Path FromTool/Directory.Build.props -SimpleMatch "<IonVersion>$version</IonVersion>" -Quiet)) {
        throw "ion new did not write IonVersion $version."
    }

    foreach ($kind in '2d', '3d', 'ecs') {
        $name = "Game$($kind.ToUpperInvariant())"
        Write-Host "`n=== ion-$kind"
        Invoke-Dotnet new "ion-$kind" -n $name --debug:custom-hive $hive
        & dotnet test $name -c Release -p:EmitCompilerGeneratedFiles=true
        if ($LASTEXITCODE -ne 0) { $failures.Add("ion-${kind}: the build or the tests failed.") }
        elseif (-not (Get-ChildItem $name/$name/obj -Recurse -Directory -Filter 'Ion.Generators')) { $failures.Add("ion-${kind}: the schedule generator did not run.") }
    }

    # Every library package together, and the module generators, without the template's settings.
    Write-Host "`n=== all modules"
    $references = $expected | Where-Object { $_ -notin 'Ion.Templates', 'Ion.Tools' } | ForEach-Object { "    <PackageReference Include=`"$_`" Version=`"$version`" />" }
    New-Item -ItemType Directory Modules | Out-Null
    @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <EmitCompilerGeneratedFiles>true</EmitCompilerGeneratedFiles>
  </PropertyGroup>
  <ItemGroup>
$($references -join "`n")
  </ItemGroup>
</Project>
"@ | Set-Content Modules/Modules.csproj
    @'
using Ion.Extensions.Networking;
using Ion.Extensions.Web;

namespace Modules;

[NetworkMessage]
public struct Greeting { public int Value; }

public sealed class Endpoints
{
	[WebSocket("/echo")]
	public void Echo(in WebSocketMessage message) { }
}
'@ | Set-Content Modules/Modules.cs
    & dotnet build Modules -c Release
    if ($LASTEXITCODE -ne 0) { $failures.Add('all modules: the build failed.') }
    else {
        foreach ($generator in $owners.Keys | ForEach-Object { $_ -replace '\.dll$' } | Where-Object { $_ -ne 'Ion.Generators' }) {
            if (-not (Get-ChildItem Modules/obj -Recurse -Directory -Filter $generator)) { $failures.Add("all modules: $generator did not run.") }
        }
    }

    # A library that declares network types needs only the abstractions; without the generator its messages are unregistered.
    Write-Host "`n=== networking library"
    New-Item -ItemType Directory NetworkTypes | Out-Null
    @"
<Project Sdk="Microsoft.NET.Sdk">
  <PropertyGroup>
    <TargetFramework>net10.0</TargetFramework>
    <AllowUnsafeBlocks>true</AllowUnsafeBlocks>
    <EmitCompilerGeneratedFiles>true</EmitCompilerGeneratedFiles>
  </PropertyGroup>
  <ItemGroup>
    <PackageReference Include="Ion.Extensions.Networking.Abstractions" Version="$version" />
  </ItemGroup>
</Project>
"@ | Set-Content NetworkTypes/NetworkTypes.csproj
    @'
namespace NetworkTypes;

[Ion.Extensions.Networking.NetworkMessage]
public struct Greeting { public int Value; }
'@ | Set-Content NetworkTypes/Greeting.cs
    & dotnet build NetworkTypes -c Release
    if ($LASTEXITCODE -ne 0) { $failures.Add('networking library: the build failed.') }
    elseif (-not (Get-ChildItem NetworkTypes/obj -Recurse -Directory -Filter 'Ion.Extensions.Networking.Generators')) { $failures.Add('networking library: the generator did not run.') }
}
finally {
    Pop-Location
    foreach ($name in $previous.Keys) { [Environment]::SetEnvironmentVariable($name, $previous[$name]) }
    if ($Keep) { Write-Host "Kept $work" }
    else {
        Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

if ($failures.Count -gt 0) { throw "The packages do not work:`n  $($failures -join "`n  ")" }
Write-Host "`nThe packages work."
