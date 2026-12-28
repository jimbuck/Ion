<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/brand/ion-lockup-dark-animated.svg">
    <img src="./docs/brand/ion-lockup-light-animated.svg" alt="Ion" width="196">
  </picture>
</p>

# Ion Engine
A small, positively-charged, schedule-based game engine for C#. Docs: https://jimbuck.github.io/Ion/

- **Modern:** Built using modern C# features and design patterns, Ion setup closely resembles ASP.NET Core in setup and configuration.
- **Modular:** Ion is a collection of modules that build on the `Ion.Core` module. You can use as many or as few modules as you want.
- **Systems:** Game code is plain classes whose attributed methods are steps of the game loop's stages. Steps are ordered explicitly, validated when the game starts, and the whole schedule can be printed.

----

## Requirements

Ion targets `net10.0` and builds with the .NET 10 SDK (pinned in `global.json`, `rollForward: latestFeature`). The source generators target `netstandard2.0` on Roslyn 4.4, so they load in any compiler from the .NET 8 SDK onwards; the schedule generator's interceptors need the .NET SDK 9.0.200 or later (see [Compile-time schedule](#compile-time-schedule-source-generator)). Games are published with NativeAOT (see below).

## Install

```sh
dotnet new install Ion.Templates && dotnet new ion-2d -n MyGame     # a new game; also ion-3d and ion-ecs
dotnet add package IonEngine                                        # or add the engine to a project
```

The engine's package is `IonEngine`; its namespace is `Ion`. The other packages are named after their projects
(`Ion.Extensions.Ecs`, `Ion.Testing`, ...).

## Building and publishing

```sh
dotnet build Ion.sln -c Release                   # zero warnings expected
xvfb-run -a dotnet test Ion.sln -c Release --no-build
dotnet publish Ion.Examples/Ion.Examples.Breakout.ECS -p:IonTarget=linux-x64      # a NativeAOT executable
ion publish Ion.Examples/Ion.Examples.Breakout.ECS --target r36s --sysroot <arm64 sysroot>   # the R36S handheld, with the ArkOS layout
```

Every dev task also runs from the repository root through npm (run `npm install` once; it only installs `cross-env` so the scripts work in any shell):

| Task | Command |
|---|---|
| First-time setup (restore .NET and the docs site) | `npm run setup` |
| Build, clean rebuild, Debug build | `npm run build`, `npm run rebuild`, `npm run build:debug` |
| Tests (all, without rebuilding, under Xvfb on Linux) | `npm test`, `npm run test:nobuild`, `npm run test:xvfb` |
| Generator tests, template tests, every slow test | `npm run test:generators`, `npm run test:templates`, `npm run test:slow` |
| Rewrite golden files | `npm run goldens:update` |
| Format, check formatting | `npm run format`, `npm run format:check` |
| Benchmarks | `npm run bench -- --filter '*Schedule*'` |
| The `ion` CLI and MCP server from source | `npm run ion -- run --headless --frames 600`, `npm run mcp` |
| Pack every package, or just the tool or templates, into `artifacts/packages` | `npm run pack`, `npm run pack:tools`, `npm run pack:templates` |
| Pack, then make and test a game from each template with the packages | `npm run check:packages` ([releasing](./docs/releasing.md)) |
| Install the tool or templates from source | `npm run install:tools`, `npm run install:templates` |
| Run a sample (arguments after `--`) | `npm run example:breakout -- --headless`, also `breakout-ecs`, `breakout-net`, `companion`, `menu`, `cubes`, `model`, `scenes`, `sprites`, `quad` |
| Docs site (dev server, install, build, preview) | `npm run docs`, `npm run docs:install`, `npm run docs:build`, `npm run docs:preview` |
| Build, test and build the docs, like CI | `npm run ci` |

`IonTarget` picks a publishing preset: `win-x64`, `win-arm64`, `osx-arm64`, `osx-x64`, `linux-x64`, `linux-arm64` or `r36s` (NativeAOT, self-contained, trimmed, invariant globalization, stripped symbols; the handheld preset adds OpenGL ES, SDL, fullscreen 640x480 and an SD card folder with a launcher). Breakout ECS is a 12.6 MB executable on linux-x64 and reaches the end of its first headless frame in about 50 ms. Windows and macOS presets publish on their own OS. The Android and iOS heads of Breakout ECS build with `-p:IonMobileHeads=true` on a machine with the workload. Presets, sizes, startup times and the mobile status are in [docs/platforms/publishing.md](./docs/platforms/publishing.md), the handheld in [docs/platforms/r36s.md](./docs/platforms/r36s.md).

## Setup

A game's `Program.cs` registers the modules and systems it uses on the builder, adds them to the schedule on the
application, and runs it:

```csharp
var builder = IonApplication.CreateBuilder(args);
builder.AddIon().AddRendering3D().AddEcs().AddEcsRendering3D().AddSystem<ModelSystem>();

using var game = builder.Build();
game.UseIon().UseRendering3D().UseEcs().UseEcsRendering3D().UseSystem<ModelSystem>();
game.Run();
```

- **Modules.** `builder.AddX()` registers a module with the application's configuration; its options delegate
  (`builder.AddIon(graphics => graphics.ClearColor = Color.Black)`, `builder.AddRendering3D(o => o.Shadows = false)`)
  applies after its configuration section is bound. `game.UseX()` adds the module's systems. `builder.AddSystem<T>()`
  registers a game system as a singleton and `game.UseSystem<T>()` adds it. The `IServiceCollection` forms
  (`builder.Services.AddRendering3D(builder.Configuration)`) remain for composing the engine by hand, as
  `Ion.Examples.Scenes` and `Ion.Examples.Quad` do.
- **Dependencies.** A module registers and adds what it needs, so `builder.AddEcsRendering3D()` and
  `game.UseEcsRendering3D()` alone make the game above. A module registered twice, directly or through another one, is
  registered once, and its options apply whichever call comes first; a system added again with `UseSystem` stays where it
  was first added (at run time and in the generated schedule). Listing the modules a game uses is still a good idea for
  the reader.

| Builder and application | Registers and adds |
|---|---|
| `AddIon`, `UseIon` | the engine core: metrics, assets, graphics and input (windowed, or headless with `--headless`), the 2D renderer, audio, scenes, coroutines, the remote protocol. `AddAudio`, `AddMetrics` (with their options), `AddScenes`, `AddCoroutines`, `AddAssets` and `AddRemote` register it too. |
| `AddRendering3D`, `UseRendering3D` | the 3D renderer, and the engine core |
| `AddEcs`, `UseEcs` | the ECS module (no other module); `AddEcsSerialization` adds the world serializers |
| `AddEcsRendering`, `UseEcsRendering` | the 2D extraction, the ECS module and the engine core (sprite batch, window) |
| `AddEcsRendering3D`, `UseEcsRendering3D` | the 3D extraction, the ECS module and the 3D renderer (with the engine core) |
| `AddPhysics2D`, `UsePhysics2D` | 2D physics, the ECS module and the engine core (the debug drawing's sprite batch); `AddPhysics2DRemote` adds its remote methods |
| `AddPhysics3D`, `UsePhysics3D` | 3D physics, the ECS module and the 3D renderer (the debug drawing) |
| `AddUi`, `UseUi` | the UI module and the engine core; `AddUiRemote` adds its remote methods |
| `AddNetworking`, `UseNetworking` | networking and the ECS module; `AddLiteNetLibTransport` and `AddLoopbackTransport` add a transport and networking |
| `AddWeb`, `UseWeb` | the web server (no other module; its HTTP listener is `Ion.Extensions.Http`) |
| `AddInputRecording`, `AddInputPlayback`, `AddScriptedInput` | input recording, playback and scripted input |

Keep the registrations in `Program.cs` (or in methods it calls) between `CreateBuilder` and `Run()`: the schedule
generator reads them there and compiles the schedule into direct calls. Tests run that same file with
`IonTestHost.UseEntryPoint<Program>()` (see [Testing](#testing)).

## Systems and the schedule

The game loop runs seven stages: `Init` (once), then every frame `First`, `FixedUpdate` (zero or more times, fixed step), `Update`, `Render`, `Last`, and `Destroy` (once). A **system** is any class registered in DI and added with `UseSystem<T>()`; each public method with a stage attribute is a **step** of that stage. A step runs and returns: there is no `next`.

```csharp
public sealed class PaddleSystem(World world, IInputState input)
{
    [Init] public void Load(GameTime dt, IWindow window) { ... }          // extra parameters are services, resolved once
    [FixedUpdate(Order = 10), After<PhysicsSystem>] public void Move(GameTime dt) { ... }
    [Render] public void Draw(GameTime dt) { ... }
}

public sealed class FrameTimer
{
    [Begin(Stage.Render, Order = -100)] public void Start(GameTime dt) { ... }
    [End(Stage.Render, Order = -100)] public void Stop(GameTime dt) { ... }   // always runs, in a finally
}

builder.AddSystem<PaddleSystem>().AddSystem<FrameTimer>();
app.UseSystem<PaddleSystem>().UseSystem<FrameTimer>().UseIon();          // registration order is only a tie breaker
app.Update((GameTime dt, IInputState input) => { ... });                 // function step with injected services
app.Render(Hud.Draw, order: 50);                                         // a static method group
```

- **Order.** `[Update(Order = n)]` (every stage attribute has `Order`, default 0). Lower runs first; ties are broken by registration order, then declaration order. `[After<T>]` and `[Before<T>]` (on a method, or on the class for all its steps; several allowed) order a step relative to every step of system `T` in the same stage, and take precedence over `Order`.
- **Scopes.** A `[Begin(stage)]`/`[End(stage)]` pair on one system wraps every step and scope that sorts after the begin in that stage; the end runs in a `finally`. Use `ScopeName` to pair several scopes of one system. Scopes are for work that brackets the rest of a stage: frame begin/end, sprite batch begin/end, profiling.
- **Engine order bands.** Engine steps use `-1000..-500` (setup: trace, window, input, graphics frame, audio, sprite batch, coroutines, scenes) and `500..1000` (teardown: window close check, event stepping), so user steps at order 0 always run between them, whether they were registered before or after `UseIon()`. The values are in `StageOrder`.
- **Function steps.** `app.Init(...)` to `app.Destroy(...)` (and `scene.Update(...)` etc.) take an `Action<GameTime>` or a delegate with up to four service parameters after `GameTime`; `order` and `name` are optional. A method group with services needs its service types spelled out: `app.Update<ILogger<Hud>>(Hud.Log)`.
- **Scenes.** `UseScene(id, scene => scene.UseSystem<T>())` builds each scene's own schedule with the same rules; the `SceneSystem` runs it at order `StageOrder.Scenes` (-500) in every stage. Scene systems are created from the scene's scope, so they may be scoped, and a system registered as a singleton (`builder.AddSystem<T>()`) is created there too, once per load, with the scene's `World`; root systems must not be scoped (ION006). Any `int` is a valid scene id, 0 included.
- **Validation.** `app.Build()` (and `Run`) plans the schedule and throws `IonScheduleException` listing every error: `ION001` unknown stage, `ION002` Before/After cycle (naming the steps), `ION003` Begin without End or the reverse, `ION004` a stage attribute on a non-public method (or a step added to a scene after it loaded), `ION005` async or `Task`-returning step, `ION006` scoped system or scoped step parameter in the root schedule, `ION007` unsupported signature (including the pre-0.3 middleware forms that take a `GameLoopDelegate next`), `ION008` unregistered parameter service, `ION009` unregistered system, `ION011` ambiguous scope, `ION015` a scene uses a system registered as a singleton instance. Warnings are logged under `Ion.Schedule`: `ION012` constraint on a system that is not in the schedule, `ION013` system without steps.
- **Printing.** `app.PrintSchedule()` returns every stage in run order with orders, `System.Method`, constraints and braces for scopes, followed by each scene's schedule; `--Ion:PrintSchedule=true` prints it at startup. This is the first thing to read when a system does not run when expected.

```text
  Render
      -850  NullSpriteBatchSystem.Begin {
      -400    TransformPropagationSystem.PropagateBeforeRender
      -300    SpriteExtractionSystem.Extract
         0    ScoreSystem.RenderScore
       700    Physics2DDebugDrawSystem.Draw
       800    MetricsOverlaySystem.Draw
       900    NullWindowSystem.CheckClosed
       950    EcsCommandsSystem.FlushRender
      -850  } NullSpriteBatchSystem.End
```

## Compile-time schedule (source generator)

`Ion.Generators` turns the schedule into code at compile time. It ships as an analyzer of the `Ion` and `Ion.Core` packages, whose build props enable its interceptor namespace, so a game that references either package needs no setup. In a project that references the generator by `ProjectReference` instead (as the samples in this repository do), add:

```xml
<PropertyGroup>
  <InterceptorsNamespaces>$(InterceptorsNamespaces);Ion.Generated</InterceptorsNamespaces>
</PropertyGroup>
<ItemGroup>
  <ProjectReference Include="path/to/Ion.Generators.csproj" OutputItemType="Analyzer" ReferenceOutputAssembly="false" />
</ItemGroup>
```

Interceptors need the .NET SDK 9.0.200 or later (Roslyn 4.12); with an older compiler, or without the namespace, the generator reports `ION014` and the game runs on the runtime path.

**What it does.** It intercepts `UseSystem`, function steps (`app.Update(...)`), `UseScene` and `Build()`/`Run()`/`RunFrames()`, and emits:

- **Pre-bound registrations.** Each system is described at compile time (steps, scopes, orders, constraints, diagnostics) with delegates that bind its methods directly, so the runtime plans and binds it without reflection. This is what makes NativeAOT publishing reflection-free.
- **A generated schedule** for each application (the registrations made on it before `Build()`/`Run()` in the same method) and each scene (its configure callback): one method per stage that calls every step directly, in plan order, with a `try/finally` per scope; systems and injected services are resolved once in its constructor. It is sorted by the same code as the runtime planner (`ScheduleSorter`, shared), so `PrintSchedule()` is identical either way.
- **Registration summaries.** For every method that takes an application or scene builder (`UseIon()`, `UseNullGraphics()`, your own `UseMyGame(app)`), an assembly attribute lists what it registers, so an application compiled later sees through helpers in other assemblies. Registrations under an `if` are included and guarded.
- **Diagnostics.** `ION001` to `ION009` and `ION011` to `ION013` become compiler errors and warnings with the runtime's messages, at the offending method (or the registration call).
- **ECS queries.** Every `[Query]` method of a `partial` system becomes a chunk loop the schedule calls directly (see [ECS](#ecs)), with diagnostics `ION301` to `ION307`.

```csharp
// Generated for the Render stage of a small game (abridged):
public override void Render(global::Ion.GameTime dt)
{
    _b1(dt);                                    // -850 NullSpriteBatchSystem.Begin (internal: bound delegate)
    try
    {
        _d7(dt);                                // -300 SpriteExtractionSystem.Extract
        _s9.RenderScore(dt);                    // 0 ScoreSystem.RenderScore
        if (_g3) _d4(dt);                       // 900 NullWindowSystem.CheckClosed (registered under an if)
    }
    finally { _e1(dt); }
}
```

**When it is used.** At `Build()`, the registrations actually made are aligned with the ones the generator saw (each carries its call site) and the runtime plan is compared with the generated order. If anything differs (a `Type` only known at run time, a plugin, a helper compiled without the generator, a registration made in a loop or through a callback the generator could not follow) the runtime binds the plan itself, from the pre-bound registrations where it has them, and logs why at `Debug` level under `Ion.Schedule`. `loop.Schedule.IsGenerated` tells which path runs. Correctness never depends on the generator seeing everything; only speed does.

**What changes for you.** Stack traces through the schedule show only your frames: every generated type and the engine's dispatch methods are `[StackTraceHidden]`.

```text
System.InvalidOperationException: Thrown by a user step.
   at MyGame.ThrowingSystem.Render(GameTime dt) in .../Systems.cs:line 12
   at Program.<Main>$(String[] args) in .../Program.cs:line 30
```

Per-frame dispatch is direct calls (32 systems in a stage: 15.7 ns against 13.3 ns for a hand-written loop of direct calls, and 67 ns for the runtime-bound schedule; see `docs/plans/benchmarks/2026-09-25-stage2-generator`). The runtime path remains the reference behaviour and is what runs when the generator is not referenced.

**Limits.** The generator cannot see the output of other source generators, so registrations whose arguments depend on generated code are left to the runtime (the scenes generator's enum overloads are library methods for this reason). `ION006`, `ION008` and `ION009` are reported only for types declared in the project that no service registration call in the project mentions; if a project registers its systems by assembly scanning, turn them off with `dotnet_diagnostic.ION009.severity = none` (the runtime check still applies).

## Events

Events are unmanaged structs on typed channels. Inject `IEvents`, emit with `Emit`, and read with an `EventReader<T>` created once (in the constructor or a field initializer) and kept in a field that is not `readonly`:

```csharp
public record struct BlockHitEvent(Entity Block);

public class ScoreSystem(IEvents events)
{
    private EventReader<BlockHitEvent> _hits = events.Reader<BlockHitEvent>();
    public int Score { get; private set; }

    [Update] public void Tally(GameTime dt) => Score += 10 * _hits.Read().Length;   // a span of every unread event
}

public class BlockSystem(IEvents events)
{
    [FixedUpdate] public void Hit(GameTime dt) => events.Emit(new BlockHitEvent(block));
}
```

- **Semantics.** An event is visible in the frame it is emitted (after the emit) and in the next one, and each reader sees each event once (two readers each see every event). `TryRead(out e)` reads one, `Read()` returns every unread event as a `ReadOnlySpan<T>` (valid until the end of the frame), `TryReadLatest(out e)` reads all and returns the newest, `Any()` peeks, `Skip()` marks everything read. A reader that reads during `FixedUpdate` also sees older events no fixed step has seen yet, so fixed-step consumers never miss an event on frames that run no fixed step (the backlog is bounded by `EventBus.MaxBacklogFrames`).
- **Cost.** One array per event type, reused frame after frame (it grows when a frame emits more than it holds and never shrinks); a reader is a struct holding the channel and a cursor. Emitting and reading do not allocate. 100 events of 4 types, each read by 8 readers: 650 ns per frame (it was 1.5 ms with the old listeners).
- **Generated bus.** With the source generator, the application's `IonApplication.CreateBuilder` call installs a generated bus: one typed channel field per event type the game (or an Ion assembly it references) uses, with a compile-time integer id per type (`EventId<T>.Value`, used in logs and traces) and an initial capacity chosen from how the type is emitted (larger when emitted in `FixedUpdate`/`Update`, larger still in a loop there). The game's own `Emit`/`Reader` calls are intercepted and write to the field directly. Types the generator cannot see (a plugin's events, calls through generic helpers) get a channel at run time on the same bus, so both coexist.
- **Diagnostics.** The generator checks event usage at compile time:

| Id | Severity | Reported when |
|---|---|---|
| `ION101` | Warning | An event type is emitted but nothing in the application or the Ion assemblies it references reads it. |
| `ION102` | Warning | An event type is read but nothing emits it. |
| `ION103` | Warning | A reader is created inside a per-frame stage method (it would start over and re-read the previous frame every time). |
| `ION104` | Error | An event payload is not an unmanaged struct (the message names the offending field). |
| `ION105` | Info | A reader reads an event in an earlier stage than the only stages that emit it, so it sees each event a frame late. |
| `ION106` | Warning | A reader is stored in a `readonly` field or exposed as a property, so reads advance a copy and never move on. |

Methods that emit or read an event type for their caller (such as `EmitChangeScene`, `Wait.For<T>()` or `IonTestHost.Collect<T>()`) are marked `[EmitsEvent]`/`[ReadsEvent]` so the generator counts their call sites; libraries compiled with the generator publish an `[assembly: EventUsage(...)]` summary of their event types.

## ECS

`Ion.Extensions.Ecs` integrates [Arch](https://github.com/genaray/Arch) 2.1 (picked by measurement against Friflo, roadmap section 5.7). Games keep Arch's own `World`, `Entity` and `QueryDescription`; the module adds a world per scope, a command buffer played back at the end of every stage, generated query loops, built-in components and systems, and the 2D and 3D render extraction (`Ion.Extensions.Ecs.Rendering`). A game library can depend on `Ion.Extensions.Ecs.Abstractions` only (the attributes, `Commands` and the components).

```csharp
builder.AddEcsRendering().AddSystem<MoveSystem>();       // with the ECS module and the engine
app.UseEcsRendering().UseSystem<MoveSystem>();

public record struct Velocity(Vector2 Value);
public record struct Frozen;

public sealed partial class MoveSystem(World world)
{
    [Init]
    public void Spawn(GameTime dt, IAssetManager assets) =>
        world.Create(new Transform2D(new Vector2(100, 100)), new Velocity(new Vector2(60, 0)), new Sprite(assets.Load<ITexture2D>("ball.png")));

    // Expanded by the generator into a loop over Arch's chunks (no delegate, no boxing), called directly by the schedule.
    [Update, Query, None<Frozen>]
    private void Move(Entity entity, ref Transform2D transform, in Velocity velocity, [Data] in float dt, Commands commands)
    {
        transform.Position += velocity.Value * dt;
        if (transform.Position.X > 2000) commands.Destroy(entity);      // structural changes go through Commands
    }
}
```

- **Worlds.** `AddEcs()` resolves `World`, `Commands` and `NameRegistry` per scope: the root provider (root systems) gets the root world, each scene scope its own world, disposed with the scene (`scene.UseEcs()` adds the ECS systems to a scene's schedule). `EcsWorlds` lists the live worlds; `FrameStats.Entities` counts their entities.
- **`[Query]`.** Parameters: components `ref T` (or `in T` to read), `Entity`, `[Data] in float` (the delta time), `GameTime`, `Commands`, `World`; filters `All<...>`, `Any<...>`, `None<...>`. The method may be private; the class must be `partial` (`ION301`). The generator emits a public hidden `__IonQuery_{Method}(GameTime, World[, Commands])` that loops over the chunks with `GetFirst`/`Unsafe.Add` in Arch's order and carries the method's stage and ordering attributes, so the schedule prints and orders it as `System.Method`. Without the generator a reflection binder runs the same method (correct, but it boxes every component: 28x slower in `EcsQueryBenchmarks`). Diagnostics: `ION302` component passed by value, `ION303` component not a struct, `ION304` a component both required and excluded, `ION305` a structural change (`world.Create`, `Destroy`, `Add`, `Remove`, `SetParent`, ...) inside the query without `Commands`, `ION306` unsupported method or parameter, `ION307` no stage attribute.
- **Structural changes.** `Commands` (Arch's `CommandBuffer`, plus `SetParent`, `RemoveParent`, `DestroyRecursive`) records creations, destructions and component adds/removes; `EcsCommandsSystem` plays them back at `StageOrder.Ecs` (950) at the end of every stage. A query that changes the world directly throws `StructuralChangeException` naming the step and the entity (checked after every entity; `[Query(Unchecked = true)]` drops the check).
- **Built-in components.** `Transform2D` (position, rotation, scale) and, for 3D, the graphics abstractions' `Transform` (position, quaternion, scale); `GlobalTransform2D`/`GlobalTransform` (world matrices, plus the 2D decomposition); `Parent`/`Children` (maintain them with `world.SetParent`); `Sprite` (texture, source rectangle, size, color, origin, depth, flip); `SpriteAnimation` (frames, rate, looping); `Aabb2D`; the tags `Visible`, `Hidden` and `MainCamera` (on an entity with a `Camera2D`); `EntityName` with `NameRegistry`.
- **Built-in systems.** `TransformPropagationSystem` (Last and Render at `StageOrder.TransformPropagation` = -400: a dirty-tree walk that recomputes only what changed, roots in query order and children in attach order; the Render pass makes a frame draw what its Update did and updates `Aabb2D`), `SpriteAnimationSystem` (Update at `StageOrder.SpriteAnimation` = 400), and `SpriteExtractionSystem` (Render at `StageOrder.Extract` = -300, inside the sprite batch scope and before the game's own Render steps): sprites without `Hidden`, culled against the main camera's view, sorted by depth, drawn with the camera's transform.
- **3D.** `AddEcsRendering3D()`/`UseEcsRendering3D()` add `Scene3DExtractionSystem` (Render at `StageOrder.Extract`, inside the 3D renderer's scope, next to the 2D extraction): every frame it submits each `MeshRenderer` + `GlobalTransform` entity without `Hidden` to the 3D renderer, adds `Camera` entities (looking down their -Z) and `DirectionalLight` (shining along -Z), `PointLight` and `SpotLight` entities, and passes the world's `SceneEnvironment` (`world.SetEnvironment(...)`) when it changes. `world.SpawnModel(model, transform)` (or `commands.SpawnModel`) turns a loaded `IModel` into entities: a root, one entity per glTF node with its transform, parent and name, and a `MeshRenderer` per primitive; `world.SetHidden(root, true)` hides it and `world.DestroyRecursive(root)` removes it. 10,000 mesh entities extract in about 80 us with no allocation.

```csharp
builder.AddEcsRendering3D();      // with the ECS module, the 3D renderer and the engine
app.UseEcsRendering3D();

[Init] public void Spawn(GameTime dt)   // in a system with World world, IRenderer3D renderer, IAssetManager assets
{
    world.SetEnvironment(new SceneEnvironment { Skybox = assets.Load<ICubemap>("Skybox").Handle });
    world.Create(Transform.LookAt(new Vector3(0, 3, 8), Vector3.Zero), new Camera { Clear = CameraClear.Skybox });
    world.Create(new Transform(Vector3.Zero, Transform.LookRotation(new Vector3(-0.5f, -1f, -0.3f), Vector3.UnitY)), new DirectionalLight(Color.White, 3f));
    world.Create(new Transform(new Vector3(2, 0.5f, 0)), new MeshRenderer(renderer.CreateMesh(MeshPrimitives.Cube()), renderer.CreateMaterial(new PbrMaterial(Color.Red))));
    world.SpawnModel(assets.Load<IModel>("Avocado/Avocado.gltf"), new Transform(Vector3.Zero, Quaternion.Identity, new Vector3(40)));
}
```
- **Serialization.** `JsonWorldSerializer` and `BinaryWorldSerializer` (`IWorldSerializer`) save the registered components of every entity and remap entity references (`Parent`, `Children`) on load; register them with `AddEcsSerialization(registry => registry.Add<T>(...))` and a source-generated `JsonTypeInfo<T>` (NativeAOT-safe; opt-in, so games that do not save worlds keep System.Text.Json's serializer out of their image). `Arch.Persistence` is not used: its 2.0.0 package does not load against Arch 2.1.
- **NativeAOT.** Arch allocates component arrays through `ArrayRegistry`; the generator registers the components of every `[Query]` (a module initializer), the module its built-ins, and `EcsComponents.Register<T>()` the rest.

## Modules

### Ion.Core
A simple, modern code-first game engine inspired by Monogame and Bevy with an API like ASP.NET Core. This core module contains the core engine and all of the core features:
  - Application builder
  - Game loop
  - Events
  - Storage

### Ion.Extensions.Assets
Adds support for loading assets such as textures, models, and sounds. Load assets through their interfaces so the game runs on any backend:

```csharp
var tiles = assets.Load<ITexture2D>("tiles.png");
var font = assets.Load<IFontSet>("Bungee-Regular.ttf").CreateStyle(24); // or assets.LoadFontSet(name, files...)
var bonk = assets.Load<ISoundEffect>("bonk.wav");
```

Loading the same path twice returns the cached instance.

**Hot reload.** With `Ion:Assets:HotReload = true` (the default in Debug builds; `IonTestHost` turns it off) an `IAssetWatcher` watches the assets folder, and `AssetReloadSystem` (added by `UseAssets()`, which `UseIon()` calls; First stage, `StageOrder.AssetReload`) reloads every cached asset loaded from a changed file at the start of the next frame, in the global cache and in every live scene scope. Loaders that implement `IReloadableAssetLoader` update the asset in place, so every holder sees the change: the headless texture and font loaders do, and the 2D renderer's texture loader re-uploads the pixels into the same GPU texture when the image keeps its size. Other assets (a texture whose size changed, the 2D renderer's fonts, sounds) are loaded again and the new instance replaces the old one in the cache. Each reload emits `AssetReloadedEvent(AssetId, PreviousAssetId)` (`InPlace` when they are equal); a failed reload (a half-written or deleted file) logs a warning and keeps the loaded asset. `watcher.Enqueue(path)` queues a reload by hand, with or without the file system watcher.

```csharp
// _reloads = events.Reader<AssetReloadedEvent>(), created once in the constructor.
while (_reloads.TryRead(out var e)) if (!e.InPlace) _tiles = assets.Load<ITexture2D>("tiles.png");
```

### Ion.Extensions.Audio
An engine-owned mixer that runs on Windows, macOS, Linux (x64 and arm64, including handhelds), iOS and Android, with no NAudio and nothing platform-specific above the output:

```csharp
var music = audio.Play(theme, bus: AudioBus.Music, loop: true, fadeIn: 2f);
audio.Play(bonk, volume: 0.8f, pitchShift: 0.1f, pan: -0.5f); // pitch in octaves, pan -1 (left) to 1 (right)
audio.SetBusVolume(AudioBus.Sfx, 0.5f);
audio.MasterVolume = 0.9f;
audio.Stop(music, fadeOut: 1f);
if (!audio.IsPlaying(music)) { /* finished */ }
```

  - **Mixer.** Float32 interleaved stereo at `Ion:Audio:OutputRate` (default 48 kHz). Voices have volume, pitch (resampled with linear or cubic interpolation), pan (linear balance), loop and fade in/out, and feed the master, sfx and music buses. The voice pool is fixed (`MaxVoices`, default 64); when it is full, `VoiceStealing.Oldest` (default) replaces the voice that started first, preferring one-shots over loops, and `VoiceStealing.Refuse` returns an invalid `VoiceHandle`.
  - **Threads.** `IAudioManager` calls only queue commands. The audio system flushes them in the `Last` stage (order `StageOrder.Audio`) into a lock-free single-producer single-consumer queue; the audio thread applies them, mixes and reports finished voices on a second queue. The audio thread never blocks and never allocates after warm-up (checked by a test).
  - **Decoding at load time.** WAV (PCM 8/16/24/32-bit, float 32/64-bit, extensible), OGG Vorbis (NVorbis) and MP3 (NLayer), all managed and NativeAOT-clean, resampled once to the output rate with a windowed-sinc filter. `ISoundEffect` has `Duration`, `Channels` and `SampleRate`. Music is decoded whole: streaming is not implemented yet.
  - **Outputs.** `IAudioOutput` (`Start(format, callback)`, `Stop`, `BufferSize`). `OpenAlAudioOutput` streams through OpenAL with a ring of `BufferCount` queued buffers of `BufferFrames` frames refilled on a dedicated thread; it loads OpenAL Soft (binaries for Windows, macOS and Linux from `Silk.NET.OpenAL.Soft.Native`) or the system OpenAL (iOS and macOS OpenAL.framework, `libopenal.so` bundled by an Android app). `NullAudioOutput` mixes on the game thread, driven by the game clock, so headless runs are deterministic and tests can capture the mix (`CaptureEnabled`, `Captured`). If the device or library is missing, a warning is logged and the null output takes over: startup never fails because of audio.
  - **Registration.** `AddAudio(config)` / `UseAudio()` use `Ion:Audio:Backend` (`Auto`, `OpenAL`, `Null`). `AddNullAudio(config)` / `UseNullAudio()` run the same mixer on the null output with `NullAudioManager`, which also records every play in `Plays`.

```json
{ "Ion": { "Audio": { "OutputRate": 48000, "MaxVoices": 64, "BufferFrames": 512, "BufferCount": 4, "Backend": "Auto", "Interpolation": "Linear", "VoiceStealing": "Oldest" } } }
```

### Ion.Extensions.Coroutines
Adds support for coroutines, allowing for async code to be run in a synchronous manner. `UseCoroutines()` steps the shared `CoroutineRunner` once per frame in Update. `ICoroutineRunner` resolved in a scene (scene systems and steps) is the scene's `ScopedCoroutineRunner`: its coroutines stop when the scene unloads, while the application's keep running. A coroutine yields `null` (next frame), a number of seconds, `Wait.For(seconds)`, `Wait.Until(predicate)`, `Wait.While(predicate)`, `Wait.For<TEvent>()`, a custom `IWait`, or a nested routine. `Wait` is an unboxed struct union stored inline in the runner, so `IEnumerator<Wait>` coroutines allocate nothing per frame (100 coroutines: 0 B per frame):

```csharp
IEnumerator<Wait> Blink()
{
    while (true)
    {
        visible = !visible;
        yield return 0.5f;                       // or Wait.For(TimeSpan.FromSeconds(0.5))
        yield return Wait.For(FadeOut());        // runs a nested routine to completion
        yield return Wait.For<PlayerHitEvent>();
    }
}
```

Plain `IEnumerator` coroutines still work, but the routine boxes every struct it yields.

### Ion.Extensions.Metrics
Frame profiling, engine counters and export (Metrics v2). `AddIon`/`UseIon` install it; on its own it is
`AddMetrics(config)` (bound from `Ion:Metrics`) and `UseMetrics()`. See "Metrics" below.

### Ion.Extensions.Graphics.Null
A headless graphics backend with no window, GPU or SDL, for tests, servers and CI. `AddNullGraphics(config)` / `UseNullGraphics()` register everything the windowed stack does:
  - `NullWindow`: sized from `Ion:Window`, emits `WindowResizeEvent` at Init and `WindowClosedEvent` from `Close()` (which ends the game loop).
  - `NullInputState`: scripted input applied at the start of the next frame: keys and buttons (`Press`, `Release`, `Tap`, `Repeat`, `Click`, `ReleaseAll`), the mouse (`SetMousePosition`, `Scroll`), text (`Type`) and gamepads (`ConnectGamepad`, `DisconnectGamepad`, `Press(pad, button)`, `Release`, `Tap`, `SetAxis`, `SetLeftStick`, `SetRightStick`).
  - `NullSpriteBatch`: draws nothing and records per-frame statistics (`LastFrame.DrawCalls`, `Sprites`, `Strings`, and the last draw commands).
  - Loaders that read texture sizes from image headers and fonts that measure text with a fixed glyph width.

### Graphics
The graphics stack is Silk.NET windowing and input, a small render hardware interface (RHI) with Vulkan and OpenGL ES
backends, and a 2D renderer written once against the RHI. `AddIon`/`UseIon`
register all of it; games depend only on `IWindow`, `IInputState`, `ISpriteBatch`, `ITexture2D` and `IFontSet`. Two RHI
backends, one set of renderers and golden images:

| Backend | Package | Targets | Windowed | Headless (CI) |
|---|---|---|---|---|
| Vulkan | `Ion.Extensions.Graphics.Vulkan` | Windows, Linux, macOS (MoltenVK), Android, iOS | swapchain on the Silk.NET window | Mesa lavapipe, no display |
| OpenGL ES 3.1 (3.0 fallback) | `Ion.Extensions.Graphics.GLES` | R36S and other linux-arm64 handhelds (Panfrost), and anywhere Vulkan is missing | the window's GL ES context | EGL surfaceless (Mesa llvmpipe), no display |

  - **Backend selection.** `Ion:Graphics:PreferredBackend` (`GraphicsConfig.PreferredBackend`): `Auto` (the default) takes
    the first available backend in platform order (`GraphicsBackendSelector`: Vulkan then OpenGL ES on desktop, OpenGL ES
    first on linux-arm64); `Vulkan` and `OpenGLES` force one; `Direct3D12`, `Metal` and `WebGPU` are reserved and throw
    `NotSupportedException`. `AddGraphics(config)` / `UseGraphics()` register the windowed stack alone (Silk.NET window,
    `AddRhiGraphics`, the 2D renderer; the Scenes sample uses them). `AddVulkanGraphics`/`UseVulkanGraphics` and
    `AddGlesGraphics`/`UseGlesGraphics` register one backend directly.
  - **`Ion.Extensions.Rendering2D`**: the sprite batch (`SpriteBatch`, registered as `ISpriteBatch`), the texture and font
    loaders, the glyph atlas and `TextureFactory` (textures from pixels in memory). `AddRendering2D()` / `UseRendering2D()`.
    - Sprites are recorded into one instance array per frame (40 bytes each: the quad's corner and edge vectors with scale
      and rotation folded in, a 16-bit UV rectangle, RGBA8 color and depth), uploaded once into the frame slot's instance
      buffer (a ring of `FramesInFlight` buffers, so nothing waits for the GPU) and drawn as ranges: one instanced draw per
      run of equal textures. Instances are a per-instance vertex buffer, so the same shaders run on GLES 3.1.
    - The sprite batch system opens a segment with default options around every Render stage, so `Draw*` work from any
      Render step. `Begin(SpriteBatchOptions)` / `End()` nest segments with other render state: `SortMode` (`Deferred`:
      submission order, the default; `Texture`: one draw call per texture; `FrontToBack` and `BackToFront`: stable depth
      sorts), `BlendMode` (`AlphaBlend`: premultiplied, the default; `Additive`; `Opaque`; `NonPremultiplied`),
      `SamplerMode` (`LinearClamp`, `PointClamp`, `LinearWrap`, `PointWrap`), `Transform` (a camera matrix, for example
      `Camera2D.GetTransform`; the default is pixel space of the target, origin top-left) and `Scissor`. Depth is a sort
      key, not a depth test.
    - `SetRenderTarget(texture, clearColor)` renders the following draws into a texture; `RenderTarget2D` is a render
      target that can also be drawn as a sprite.
    - Debug shapes: `DrawRect`, `DrawLine`, `DrawPoint`, and the `DrawCircle`/`DrawRectOutline` extensions (on any
      `ISpriteBatch`).
    - Text: `DrawString` lays a string out once with FontStashSharp and caches the glyph quads per font and string, so
      drawing the same text every frame allocates nothing; glyphs live in an atlas owned by the renderer.
      `IFont.MeasureString` and `LineHeight` are implemented.
    - Textures are decoded with StbImageSharp, premultiplied, given a full mip chain and uploaded with `IQueue.WriteTexture`.
      Hot reload updates a texture in place when its size is unchanged.
    - Statistics for the metrics module: `ISpriteBatchStatistics.LastFrameStatistics` (draw calls, sprites, triangles).
  - **RHI** (`Ion.Extensions.Graphics.Rhi`, in `Ion.Extensions.Graphics.Abstractions`): a small WebGPU-shaped abstraction:
    `IGraphicsDevice`, `IQueue`, `IBuffer`, `ITexture`, `ITextureView`, `ISampler`, `IShaderModule`, `IBindGroupLayout`,
    `IBindGroup`, `IPipelineLayout`, `IRenderPipeline`, `ICommandEncoder`, `IRenderPassEncoder`, `ICommandBuffer` and
    `ISurface`, with descriptor structs and enums. Clip space is WebGPU's (y up, depth 0 to 1). Frames in flight are
    explicit (`BeginFrame`/`EndFrame`, driven by the graphics system) and disposal is deferred until the GPU is done. The
    GLES 3.1 constraints (bind groups flattened to uniform block bindings and texture units, no storage buffers in the
    vertex stage) are documented on the types. Systems render through `IGraphicsFrame` (the frame's color and depth
    targets and clear-on-first-use attachments) and capture frames with `IScreenshotSource`.
  - **`Ion.Extensions.Windowing.SilkNet`**: `AddSilkWindowing(config)` / `UseSilkWindowing()`. A GLFW or SDL window
    (`Ion:Window:Platform` = `Auto`, `Glfw` or `Sdl`, registered explicitly, no reflection) created at Init and pumped by
    Ion's loop in `First` (never `IWindow.Run`); resize, focus and close events on `IEvents`; keyboard, mouse, wheel, text
    and gamepads fed into the shared `InputTracker`; fullscreen, borderless and resizable from `Ion:Window`.
  - **`Ion.Extensions.Graphics.Vulkan`**: `AddVulkanGraphics(config)` / `UseVulkanGraphics()`. The Vulkan backend on
    `Silk.NET.Vulkan`: swapchain with recreation on resize, 2 or 3 frames in flight (`Ion:Graphics:FramesInFlight`), staging
    uploads, SPIR-V shaders, validation in Debug builds when the Khronos layer is installed (`Ion:Graphics:Validation`),
    `Ion:Graphics:Adapter` to pick a GPU. macOS and iOS run it over MoltenVK (ship `libMoltenVK.dylib`, for example from
    `Silk.NET.MoltenVK.Native`); the portability extensions are enabled automatically. Windowed screenshots need
    `Ion:Graphics:RetainLastFrame=true` (a copy per frame).
  - **`Ion.Extensions.Graphics.GLES`**: `AddGlesGraphics(config)` / `UseGlesGraphics()`. The OpenGL ES backend on `Silk.NET.OpenGLES`: command buffers replayed at submit (same queue ordering as Vulkan), frames in flight on fence syncs, bind groups flattened to uniform block binding points and texture units (`group * 8 + binding`, the same numbers the shader build writes into the GLSL ES), sampler objects, cached framebuffer objects, readback through a pixel pack buffer; the window surface renders offscreen and is blitted with a vertical flip at present, so every backend has texture row 0 at the top. Windowed it uses the Silk.NET window's context (the window is created with the GL ES API); headless it creates an EGL context (Mesa's surfaceless platform, or a pbuffer). `Ion:Graphics:Gles:MaxFeatureLevel` (`Es30`, `Es31`, `Es32`) forces the fallbacks for testing. See [docs/platforms/r36s.md](./docs/platforms/r36s.md) for the handheld profile and the linux-arm64 publish.
  - **`Ion.Extensions.Graphics.Headless`**: an RHI backend without a window, rendering into an offscreen target sized from
    `Ion:Window`, with the 2D renderer, capturing RGBA8 frames and PNG files. With `AddIon`, turn it on with
    `Ion:Headless=true` plus `Ion:Headless:Render=true`; the backend follows `Ion:Graphics:PreferredBackend` (Mesa lavapipe,
    `mesa-vulkan-drivers`, for Vulkan on Linux CI; EGL with Mesa, `libegl-mesa0`, for OpenGL ES; `Auto`: the first
    available). It also hosts `AddRhiGraphics(config)` / `UseRhiGraphics()`, which picks the backend the same way for a
    window.
  - **Shaders** are GLSL 4.5 compiled at build time: import `Ion/Ion.Shaders/Ion.Shaders.targets` and add
    `<IonShader Include="Shaders/*.vert;Shaders/*.frag" />`. Each shader becomes embedded SPIR-V (Shaderc) and GLSL ES 3.10
    (SPIRV-Cross), loaded with `EmbeddedShaders`; errors fail the build with file and line.

To render with the RHI directly (a custom renderer next to the sprite batch), take `IGraphicsFrame` in a system and create
GPU resources in an `[Init]` step (see `Ion.Examples/Ion.Examples.Quad`):

```csharp
var builder = IonApplication.CreateBuilder(args);
builder.AddIon().AddSystem<MyRenderSystem>();                // takes IGraphicsFrame; creates GPU resources in [Init]

using var game = builder.Build();
game.UseIon().UseSystem<MyRenderSystem>();
game.Run();
```

NativeAOT: the samples publish with `-p:PublishAot=true` (the quad sample also for `linux-arm64`, see
[docs/platforms/r36s.md](./docs/platforms/r36s.md)) with no warnings from Ion; the remaining third-party warnings and
why they are harmless are listed in [docs/plans/spikes/2026-silknet-spike.md](./docs/plans/spikes/2026-silknet-spike.md).

### 3D
`Ion.Extensions.Rendering3D` is the 3D renderer, written once against the RHI (Vulkan and OpenGL ES render the same
pixels). It is immediate mode: every frame, Render steps submit cameras, lights and mesh renderers, and the renderer
culls, sorts, batches and draws them when the Render stage closes, with the sprite batch drawn on top as the last pass.
The ECS extraction (`AddEcsRendering3D()`, see [ECS](#ecs)) calls the same API for entities. It registers the engine
core (`AddIon`) too:

```csharp
builder.AddRendering3D(options => options.Shadows = true);  // Ion:Rendering3D: ShadowMapSize, ShadowDistance, DepthPrepass, MaxCameras
app.UseRendering3D();                                       // with UseIon

public sealed class Scene(IRenderer3D renderer, IAssetManager assets)
{
    MeshHandle _cube; MaterialHandle _red; IModel _model = null!;

    [Init] public void Load(GameTime dt)
    {
        _cube = renderer.CreateMesh(MeshPrimitives.Cube());
        _red = renderer.CreateMaterial(new PbrMaterial(Color.Red, metallic: 0f, roughness: 0.4f));
        _model = assets.Load<IModel>("Avocado/Avocado.gltf");
        renderer.SetEnvironment(new SceneEnvironment { Skybox = assets.Load<ICubemap>("Skybox").Handle });
    }

    [Render] public void Draw(GameTime dt)
    {
        renderer.SetCamera(new Camera { Clear = CameraClear.Skybox }, Transform.LookAt(new Vector3(0, 3, 8), Vector3.Zero));
        renderer.AddLight(new DirectionalLight(Color.White, 3f), new Vector3(-0.5f, -1f, -0.3f));
        renderer.Draw(_cube, _red, Matrix4x4.CreateTranslation(2, 0.5f, 0));
        renderer.Draw(_model, Matrix4x4.CreateScale(40));
    }
}
```

  - **Data types** (plain unmanaged structs in `Ion.Extensions.Graphics`, usable as ECS components): `Transform`,
    `Camera` (perspective or orthographic, viewport, clear color or skybox, priority, render target, culling mask),
    `MeshRenderer` (mesh, material, shadows, layer mask), `DirectionalLight`, `PointLight`, `SpotLight`,
    `SceneEnvironment` (ambient, skybox), `UnlitMaterial`, `PbrMaterial` (metallic-roughness with normal, occlusion and
    emissive maps, `AlphaMode` opaque, mask or blend, double sided), handles (`MeshHandle`, `MaterialHandle`,
    `TextureHandle`, `RenderTargetHandle`), `Aabb`, `BoundingSphere` and `Frustum`; `MeshData` and `MeshPrimitives` (cube,
    sphere, plane, cylinder).
  - **Pipeline**: extract (submissions copied into flat arrays), prepare (world bounds, views, light lists, a shadow fit
    snapped to shadow map texels; view uniforms and 96-byte instance data uploaded into per-frame rings), queue and sort
    (frustum and layer culling per camera; opaque binned by pipeline, material and mesh, front to back; blended back to
    front; one instanced draw per run of mesh and material), then a render graph: shadow map, optional depth prepass,
    opaque, skybox, transparent, your passes, the 2D overlay. 10,000 mesh renderers take about 1.2 ms of CPU with shadows
    and allocate nothing per frame (`Renderer3DBenchmarks`).
  - **Shading**: unlit and PBR (Cook-Torrance GGX, Lambert, one shadowed directional light with PCF, up to 8 point, spot
    and extra directional lights per camera, ambient from the skybox's mips), a skybox from a cube map, standard depth
    in WebGPU clip space. Custom material shaders plug into the same passes (`CreateMaterialShader`). Several cameras
    per frame (split screen, priorities), render targets that materials and sprites can sample.
  - **Render graph**: `RenderGraphPass` with declared texture reads and writes; the graph orders, culls unused passes
    and pools transient textures by lifetime. Add a post effect with `Renderer3D.AddPass`.
  - **Assets**: `Load<IModel>("model.gltf")` (glTF 2.0 and GLB: meshes, metallic-roughness materials, textures, node
    tree; no skinning yet) and `Load<ICubemap>("Folder")` (six faces: `px nx py ny pz nz`).
  - Without a GPU (`--Ion:Headless=true`) the CPU pipeline still runs, so `IRenderer3D.LastFrameStatistics` (visible,
    culled, batches, draw calls, triangles, shadow casters) can be asserted in tests; the draw calls and triangles also
    reach `FrameStats`.

The design (pipeline, graph API, bind group conventions for custom materials, what the ECS extraction does) is in
[docs/design/ion-rendering3d.md](./docs/design/ion-rendering3d.md).

### UI
`Ion.Extensions.UI` is an immediate-mode UI on the 2D renderer: Update steps describe the UI every frame with the `Ui`
context, and interactive widgets report what happened to them. The calls are laid out once per frame (flex-style) and
kept as the hit-test tree and as an inspectable tree (`IUiTree`, in the dependency-free `Ion.Extensions.UI.Abstractions`)
that tools and the remote protocol read and drive by path. It registers the engine core (`AddIon`) too:

```csharp
builder.AddUi();
app.UseUi();                // with UseIon; Update scope at StageOrder.UiFrame (-550), drawing at StageOrder.Ui (700)

public sealed class Menu(Ui ui)
{
    bool _music = true; float _volume = 0.8f; string _name = "Player";

    [Update] public void Build(GameTime dt)
    {
        using (ui.Panel("options", new UiStyle { Width = 480 }))
        {
            ui.Label("Options", scale: 1.6f);
            ui.Toggle("Music", ref _music);
            ui.Slider("Volume", ref _volume, 0, 1, step: 0.05f);
            ui.TextInput("Name", ref _name);
            if (ui.Button("Back") || ui.BackPressed) { /* change screen */ }
        }
    }
}
```

  - **Widgets**: `Panel`, `Row`, `Column`, `ScrollView` (clipped with a scissor segment, wheel and focus scrolling),
    `Label` (also from a `ReadOnlySpan<char>`, interned), `Button`, `Toggle`, `Slider`, `TextInput`, `List`, `Spacer`,
    and `Disabled` scopes. Containers return a `UiScope` to dispose, or close with `ui.End()`. Identity comes from an
    explicit key or the call site.
  - **Layout** (`UiStyle`): row/column, fixed, min and max sizes, grow, padding, gap, justify, cross alignment, wrap.
  - **Theme** (`UiTheme`): font, colors, metrics, nine-slice skins for panels and buttons, key repeat timing.
  - **Input**: pointer (mouse; touch arrives as the mouse), keyboard and gamepad focus navigation (arrows, D-pad or stick
    move the focus; Enter, Space or A activate; Escape or B go back), text editing, key repeat. The first widget takes
    the focus automatically, so a gamepad-only handheld (the R36S) can drive every screen.
  - **Tree**: `IUiTree` lists the nodes (path such as `options/Volume`, kind, text, rectangle, enabled, focused, value)
    and queues `Click`, `SetValue`, `Focus`, `Type` and `Back`, applied at the start of the next frame's Update as the
    equivalent input would be. `Ion.Examples.Menu.Tests` drives the menu sample end to end through it, and through the
    remote protocol: `builder.AddUiRemote()` (`Ion.Extensions.UI.Remote`) adds `ui.tree`, `ui.click`, `ui.set_value`,
    `ui.focus`, `ui.type` and `ui.back` (and `Ion.Extensions.Physics2D.Remote` adds `physics2d.bodies` and `physics2d.raycast`).
  - Nothing is allocated per frame once every widget has been seen (tested); `UiBenchmarks` measures a 500-widget screen.

For debug windows and in-game tools, `Ion.Extensions.ImGui` runs Dear ImGui (Hexa.NET.ImGui) on Ion's input, clock and
RHI: `builder.Services.AddImGui(builder.Configuration)` and `app.UseImGui()`, then `ImGui.*` calls from any step. It is
drawn on top of the frame on every backend; `ImGuiHost.WantCaptureMouse` and `WantCaptureKeyboard` tell the game when
input was meant for ImGui. See [Dear ImGui](https://jimbuck.github.io/Ion/interaction/ui/dear-imgui/).

The API, layout model, tree contract and theme are in [docs/design/ion-ui.md](./docs/design/ion-ui.md).

### Web server
`Ion.Extensions.Web` embeds an HTTP/1.1 and WebSocket server for companion apps and integrations. Endpoints are
ordinary methods on systems; the routing generator (`Ion.Extensions.Web.Generators`, referenced as an analyzer) turns
them into a static route table, and the server calls them on the game thread at the end of a frame
(`StageOrder.Web`), so they touch game state freely:

```csharp
builder.AddWeb().AddSystem<ScoreSystem>();              // --Ion:Web:Enabled=true (off by default, loopback only)
app.UseIon().UseWeb().UseSystem<ScoreSystem>();

[WebJson(typeof(GameJson))]
public sealed class ScoreSystem
{
    [Http("GET", "/score")] public ScoreInfo Score() => new(_score, _lives);
    [Http("POST", "/players/{id}/name")] public void Rename(int id, [FromBody] string name) { /* ... */ }
    [WebSocket("/events")] public void Events(in WebSocketMessage message) { /* connected, text, binary, disconnected */ }
}
```

Static files (`Ion:Web:StaticFiles`), push channels (`IWebServer.Channel(path).Broadcast(...)`), JSON through
System.Text.Json source generation, and the remote protocol at `/rpc` when both modules run. A LAN bind is an explicit,
logged opt-in that generates a token for mutating endpoints; browser origins other than the server's own are refused
unless allowed. `Ion.Examples.Companion` is a paddle game driven from a phone. See
[docs/design/ion-web.md](./docs/design/ion-web.md).

### Running headless
`AddIon(config)` switches graphics and audio to the headless backends when `Ion:Headless` is `true` or `Ion:Graphics:Output` is `None`, and `UseIon()` adds the matching systems. Any game that depends only on the interfaces (`IWindow`, `IInputState`, `ISpriteBatch`, `IAudioManager`, `ITexture2D`, `IFontSet`, `ISoundEffect`) runs without a GPU, window or audio device:

```sh
dotnet run --project Ion.Examples/Ion.Examples.Breakout.ECS -- --Ion:Headless=true
```

In tests, resolve `NullInputState` to script input and `NullSpriteBatch` / `NullAudioManager` to assert on what was drawn and played, or use `IonTestHost` (below). Add `--Ion:Headless:Render=true` to render for real into an offscreen target (Vulkan on lavapipe, or OpenGL ES through EGL with `--Ion:Graphics:PreferredBackend=OpenGLES`): `ISpriteBatch` becomes the 2D renderer's sprite batch, textures and fonts are loaded to the GPU, and frames can be captured (`IonTestHost.WithRendering()`, `Screenshot()`, `GoldenImage`).

### Tools for agents and CI
The `ion` tool (`Ion/Ion.Tools`, a dotnet tool) and the remote protocol make a game drivable without a human:

```sh
ion new ecs Arena                                  # also 2d, 3d; each with CLAUDE.md, a headless test and a snapshot test
ion run --headless --frames 600 --seed 1 --screenshot out/frame.png --summary out/run.json   # exit code reflects exceptions
ion diff out/frame.png Golden/frame.png            # golden-image comparison with a diff PNG
ion schedule                                       # the schedule, stage by stage
ion trace --frames 300 --out trace.json            # Chrome trace (Perfetto)
ion bench <filter>                                 # the benchmarks, in Release
ion mcp                                            # MCP server for coding agents: claude mcp add ion -- ion mcp
dotnet run -- --remote-allow-mutations             # JSON-RPC inspection (world.query, world.mutate_components, screenshot, input.send, ...)
```

Every game understands the run settings without the tool (`--headless`, `--Ion:Run:Frames=600`, `--Ion:Run:Screenshot=...`, `--Ion:Run:Summary=...`, `--Ion:Seed=1`). The remote protocol is off unless asked for, listens on loopback only, requires a per-run token from an owner-only file, grants writes only with `--remote-allow-mutations`, and is compiled out of Release builds unless `IonRemote=true`. See [docs/agentic/README.md](./docs/agentic/README.md) and [docs/design/ion-remote.md](./docs/design/ion-remote.md).

### Input
`IInputState` is captured once per frame at the start of `First` and is read-only for the rest of the frame. Both backends keep it in one shared `InputTracker` (in `Ion.Core.Abstractions`) with fixed-size storage and no per-frame allocation: `ulong` bitsets indexed by `Key` for held, pressed and released keys, a 32-bit mask for mouse buttons, mouse position and delta, the wheel, the frame's text input and eight gamepad slots.

```csharp
if (input.Pressed(Key.S, ModifierKeys.Control)) Save();         // Ctrl+S, whichever key went down first
if (input.Modifiers.HasFlag(ModifierKeys.Shift)) speed *= 2;     // held modifiers, from the held keys
name += input.Text.ToString();                                    // text typed this frame (layout and IME applied)
var pad = input.Gamepad(0);                                       // never null; IsConnected tells
if (pad.Pressed(GamepadButton.A)) Jump();
var move = pad.LeftStick;                                         // dead zone applied (Ion:Input:GamepadDeadZone, default 0.15)
foreach (var p in input.Gamepads) { /* connected gamepads */ }
```

  - **Edges.** A key pressed and released within one frame reports both `Pressed` and `Released` for that frame. Key repeats mark a key held without a `Pressed` edge.
  - **Modifiers.** `Pressed(key, modifiers)` and `Released(key, modifiers)` test the modifiers reported with that key event and match when at least one of the requested flags was held; `ModifierKeys.None` never matches (use `Pressed(key)`). `Modifiers` is the level state derived from the held modifier keys, which are also ordinary keys (`Down(Key.ShiftLeft)`).
  - **Focus loss** releases every held key and mouse button without a `Released` edge, since the key up events go to another window. Gamepads are not affected.
  - **Gamepads.** Buttons use the SDL game controller layout (`GamepadButton`), sticks range from -1 to 1 with a radial dead zone and triggers from 0 to 1. The Silk.NET windowing module feeds real ones (GLFW or SDL) into the same tracker, and the headless backend scripts them.

**Recording and playback.** `builder.AddInputRecording("input.ioni")` writes every frame's input events to a compact binary file (completed when the application is disposed); `builder.AddInputPlayback("input.ioni")` replays it at the recorded frame numbers, replacing device and scripted input until the recording ends. Replaying into an `IonTestHost` reproduces the same `Pressed`/`Down` sequence frame by frame, which makes a recorded play session a deterministic test. `InputRecorder` and `InputPlayer` can also be used directly (`InputTracker.Recorder`, `InputTracker.Playback`, or `InputPlayer.Play(frame, sink)` into any `IInputEventSink`).

#### Input and fixed steps
`IInputState` edges (`Pressed`, `Released`), deltas (`WheelDelta`, `MouseDelta`) and `Text` depend on the stage that reads them. From `First`, `Update`, `Render` and `Last` they describe the current frame. From `FixedUpdate` they describe everything since the previous fixed step, so a click is seen by exactly one fixed step even when `MaxFPS` is above `FixedUpdateRate` and some frames run no fixed step. Events get the same guarantee: an event that leaves the two-frame window before any fixed step ran is still delivered to readers in `FixedUpdate`. The loop publishes the running stage through `ILoopContext`.

## Testing
`Ion.Testing` runs a game headless on a deterministic `FixedStepClock` (one 60 Hz fixed step per frame by default), so tests can step it frame by frame and assert on services, draw counts, sounds and events:

```csharp
using Ion.Testing;

using var host = new IonTestHost()          // or new IonTestHost(TimeSpan.FromSeconds(1.0 / 120))
    .WithConfiguration("Ion:Seed", "42")
    .Configure(services => services.AddSingleton<ScoreSystem>())
    .WithSystem<PlayerSystem>();              // steps ordered by Order, then in the order systems were added

var scores = host.Collect<ScoredEvent>();     // records every ScoredEvent the game emits

host.Step(10);                                // builds the app, runs Init, then 10 frames
host.Input.Click(MouseButton.Left);           // applied at the start of the next frame
Assert.True(host.RunUntil(() => scores.Count > 0, maxFrames: 600));

Assert.True(host.SpriteBatch.LastFrame.Sprites > 0);
Assert.NotEmpty(host.Audio.Plays);
Assert.Equal(1, host.Get<ScoreSystem>().Lives);
```

`host.Audio` is the headless `NullAudioManager`: set `host.Audio.NullOutput.CaptureEnabled = true` before stepping to assert on the mixed samples (`host.Audio.NullOutput.Captured`).

`Configure` and `ConfigureApp` add service registrations and schedule setup, `WithConfiguration` adds settings. Disposing the host runs Destroy and disposes the application.

**Testing the game's own `Program.cs`.** `UseEntryPoint<Program>(args)` runs the game's entry point, the way ASP.NET Core's `WebApplicationFactory<Program>` does: the program runs on its own thread up to `game.Run()`, which hands the application it built to the host instead of starting the loop (and returns when the host is disposed, so `using var game` disposes it). The host's configuration (headless, `WithConfiguration`, `WithArgs`) is in place when the program creates its builder, so it reads it while it registers; the host's services (`Configure`, the deterministic clock) are added after the program's and win; `ConfigureApp` and `WithSystem` add to its schedule. With nothing added, the game runs the schedule the generator compiled for `Program.cs` (`host.Loop.Schedule.IsGenerated`). An exception thrown before `Run()`, or a program that never gets there, fails the test with a message that says so. `IonTestHost.RunEntryPoint<Program>(frames, host => ...)` runs frames and returns the outcome, and `IonEntryPoint.Start<Program>(...)` hands over the application to drive yourself (a windowed run on the real clock). The Ion generator declares the `Program` class of top-level statements public, so a test project can name it. `UseGame(configure, use)` and `Run<TGame>` (an `IIonGame`) still build a game from setup delegates. Every sample's tests run its `Program.cs` this way (`Ion.Examples/Ion.Examples.Breakout.ECS.Tests` plays 600 frames of Breakout with the autopilot and checks the run is deterministic).

**Screenshots and golden images.** `WithRendering(width, height)` turns on headless rendering (`Ion:Headless:Render=true`, on Vulkan by default, or OpenGL ES with `Ion:Graphics:PreferredBackend=OpenGLES`); systems then render through `IGraphicsFrame` and `Screenshot()` returns the last frame as RGBA8 pixels (it throws `NotSupportedException` when rendering is off). `GoldenImage.AssertMatches(shot, "Golden/quad.png", tolerance: 2)` compares it with a golden PNG, writes a missing golden (and fails, so CI never passes silently) and writes `.actual.png` and `.diff.png` next to the golden on a mismatch; `ION_UPDATE_GOLDEN=1` refreshes goldens. The 2D sprite batch is not on the RHI yet, so sprites are still only recorded in this mode.

```csharp
using var host = new IonTestHost().WithRendering(64, 64).WithSystem<QuadSystem>();
host.Step(3);
GoldenImage.AssertMatches(host.Screenshot(), "Golden/quad_64.png", tolerance: 2);
```

## Metrics
Every frame the game loop writes a `FrameStats` (frame and idle time, fixed steps, `draw_calls`, `sprites`, `triangles`,
`entities`, `events_emitted`, GC collections per generation and the bytes the loop thread allocated) into a preallocated ring of the last
`Ion:Metrics:HistoryFrames` frames (default 300). With profiling on, the ring also records a span per stage, per step and
scope of the schedule (the generated schedule brackets every call with `Stopwatch.GetTimestamp()`), and per
`MetricsScope`, as interned ids with two timestamps: nothing allocates and no string is touched until a trace is exported.

```csharp
public sealed class PhysicsSystem(IMetrics metrics)
{
    private static readonly SpanId Solve = MetricsIds.Register("Physics.Solve");   // registered once
    private readonly MetricsCounter _contacts = metrics.Counter("contacts");        // handles, no lookup per frame
    private readonly MetricsGauge _bodies = metrics.Gauge("bodies");

    [FixedUpdate]
    public void Step(GameTime dt)
    {
        using (metrics.Profiler.Scope(Solve)) { /* ... */ }   // a no-op below 1 ns when profiling is off
        _contacts.Add(3);
        _bodies.Set(120);
    }
}
```

`metrics.Histogram("name")` records values per frame (count, sum, min and max in the frame log). Engine counters come from
`IFrameStatsSource` services (the sprite batch through `ISpriteBatchStatistics`, the event bus, and `entities` from the
ECS module's worlds, registered by `AddEcs()`). In tests, `IonTestHost.LastFrame` has the last
frame's stats and `IonTestHost.Metrics` the rest:

```csharp
host.Step();
Assert.Equal(3, host.LastFrame.DrawCalls);
Assert.Equal(1, host.LastFrame.FixedSteps);
```

Configuration (`Ion:Metrics`): `HistoryFrames` (300), `SpansPerFrame` (512), `Profiling` (false), `TraceOutput`
(`trace.json`), `FrameLog` (off), `FrameLogFlushFrames` (60), `CaptureKey` (`F9`), `CaptureFrames` (120), `Meter` (true),
`Overlay` (false), `OverlayFont`, `OverlayFontSize` (16), `OverlayRefreshSeconds` (0.25).

**Capture a trace.** Press F9 in a running game (or call `IMetrics.Capture(frames)`) to record the next 120 frames with
profiling on and write them to `Ion:Metrics:TraceOutput` as a Chrome trace; open it in [Perfetto](https://ui.perfetto.dev)
or `chrome://tracing`. Each frame is a slice with its stats as arguments, every span a nested slice on the thread that
recorded it, and the counters show as tracks. `--Ion:Metrics:Profiling=true` records from the start and writes the kept
frames (bounded by the history, so a 10-minute run writes the last 300 frames) when the game exits;
`IMetrics.WriteTrace(path, frames)` writes them on demand, and `MetricsExporter.WriteChromeTrace(path, frames)` writes any
list of `FrameProfile`s.

```sh
dotnet run --project Ion.Examples/Ion.Examples.Breakout.ECS -- --Ion:Metrics:Profiling=true --Ion:Metrics:TraceOutput=trace.json
```

**Read the frame log.** `--Ion:Metrics:FrameLog=frames.jsonl` writes one JSON object per frame (JSON Lines), the format
agents and scripts read:

```json
{"frame":299,"delta_ms":8.4,"frame_ms":8.341,"idle_ms":7.943,"work_ms":0.399,"fps":119.89,"fixed_steps":1,"draw_calls":607,"sprites":620,"triangles":1240,"entities":105,"events_emitted":0,"gc_gen0":0,"gc_gen1":0,"gc_gen2":0,"allocated_bytes":37520,"spans":0,"dropped_spans":0,"counters":{"blocks_hit":2},"gauges":{"balls":6}}
```

```sh
dotnet run --project Ion.Examples/Ion.Examples.Breakout.ECS -- --Ion:Headless=true --Ion:Metrics:FrameLog=frames.jsonl
jq -s 'map(.work_ms) | add / length' frames.jsonl        # mean work time per frame
```

**dotnet-counters.** The `Ion` meter publishes `ion.frame.duration` (histogram, ms), `ion.fps`, `ion.frames`, the last
frame's `ion.frame.*` counters and every game counter, gauge and histogram under its own name:

```sh
dotnet-counters monitor -n Ion.Examples.Breakout.ECS --counters Ion
```

**Overlay.** `--Ion:Metrics:Overlay=true --Ion:Metrics:OverlayFont=Bungee-Regular.ttf` draws fps, frame time, draw
calls and the game counters with the sprite batch (any backend). `IMetricsOverlaySource.Lines` gives the same text to
anything else that draws.

**Tracy.** `Ion.Extensions.Metrics.Tracy` streams spans as live Tracy zones, frame marks and counter plots. It is a
separate project because it carries the native TracyClient (win-x64 and linux-x64 only); its bindings are source-generated
P/Invokes and it publishes with NativeAOT without warnings. The Breakout ECS sample references it behind the `TRACY` symbol:

```sh
dotnet run --project Ion.Examples/Ion.Examples.Breakout.ECS -p:IonTracy=true    # then connect the Tracy profiler
```

**Compiling profiling out.** Span recording is behind the `Ion.Metrics.Profiling` feature switch. Setting
`<IonMetricsProfiling>false</IonMetricsProfiling>` in a game's project makes the schedule generator emit no brackets, and a
trimmed or NativeAOT publish substitutes `FrameProfiler.IsProfilingEnabled` with `false` and removes every other recording
site (the frame stats, frame log, meter and overlay keep working). The default keeps profiling available in Release
builds, off until turned on.

### Ion.Extensions.Physics2D and Ion.Extensions.Physics3D
ECS physics: `Ion.Extensions.Physics2D` on Box2D v3 (picked by a 10,000-body benchmark on x64 and arm64) and `Ion.Extensions.Physics3D` on BepuPhysics v2. An entity with a `Collider2D` (or `Collider3D`) and a transform is a body, static unless it has a `RigidBody2D`/`RigidBody3D`; `Joint2D`/`Joint3D` connect two bodies. The physics step runs in FixedUpdate at `StageOrder.Physics` (-700), before the game's fixed steps: it pushes what game code changed (kinematic bodies are driven to their transform), steps with the fixed delta, writes the moved bodies back into their transforms and velocities, and emits `Collision2D`/`Trigger2D` (`Collision3D`/`Trigger3D`) begin and end events on `IEvents`. `IPhysicsWorld2D`/`IPhysicsWorld3D` (one per scope, like the ECS `World`) has ray casts, overlaps and impulses. `--Ion:Physics2D:DebugDraw=true` draws every collider over the frame. Stepping is deterministic (replay tests hash 10,000 steps); see `docs/design/ion-physics.md`.

```csharp
builder.AddPhysics2D(physics => physics.UnitsPerMeter = 64);   // with the ECS module and the engine
app.UsePhysics2D();

world.Create(new Transform2D(position), Collider2D.Circle(16) with { Restitution = 1 }, RigidBody2D.Dynamic(new Vector2(0, -100)));
```

### Ion.Extensions.Networking
Multiplayer networking (`docs/design/ion-networking.md`): server-authoritative replication of ECS components marked `[Replicated]` (or `[assembly: ReplicateComponent(typeof(T))]` for types declared elsewhere), typed `[NetworkMessage]` structs, and the handshake and security checks of anything that listens on a socket. The networking generator (`Ion.Extensions.Networking.Generators`) writes a full and a field-wise delta serializer per type and a registry whose hash both sides compare in the handshake (diagnostics ION201 to ION210); nothing is reflected. Every fixed step closes with a snapshot capture into a ring (a `FixedUpdate` End scope at `StageOrder.Network`), which the server delta-encodes against each client's acknowledged tick; clients apply the newest snapshot, interpolate `[Interpolated]` components of remote entities, predict `[Predicted]` components of their own entities from their inputs and reconcile against the server. `INetworkMessages`/`NetworkReader<T>` mirror `IEvents`/`EventReader<T>`. Transports: the deterministic `LoopbackTransport` (seeded latency, jitter, loss and reordering, for tests of a server and clients in one process) and the LiteNetLib UDP transport (`Ion.Extensions.Networking.LiteNetLib`). A dedicated server is the game run with `--Ion:Headless=true --Ion:Network:Mode=Server`.

```csharp
[Replicated, Interpolated] public record struct Position(Vector2 Value);
[NetworkMessage(Direction = MessageDirection.ClientToServer)] public record struct Fire(float Angle);

builder.AddIon().AddNetworking().AddLiteNetLibTransport();     // networking brings the ECS module
app.UseIon().UseNetworking();
```

### Ion.Extensions.Scenes
Adds support for scenes that each have their own scope for dependency injection and their own schedule, run by the `SceneSystem` step (see "Systems and the schedule"). A scene change can be animated: `events.EmitChangeScene(Scene.Level, SceneTransition.Fade(0.5f))` keeps the old scene running while the fade covers it, loads the new scene under the covered frame and fades it in, on game time. `SceneSystem.Transition` exposes the phase, progress and coverage; `SceneFadeSystem` (added by `UseIon()`) draws fades with the 2D renderer, and `SceneTransition.Custom(style, ...)` transitions are drawn by the game.

----

## Built Using/Inspired By
  - [Silk.NET](https://github.com/dotnet/Silk.NET) for windowing, input, Vulkan, Shaderc and SPIRV-Cross
  - [FontStashSharp](https://github.com/FontStashSharp/FontStashSharp) for text and [StbImageSharp](https://github.com/StbSharp/StbImageSharp) for image decoding
  - [Peridot by Ezequias Silva](https://github.com/ezequias2d/peridot) for Sprite Batch
  - [Coroutines by ChevyRay](https://github.com/ChevyRay/Coroutines)

## Roadmap

An area is checked once everything under it is done. The staged plan, with the benchmark baseline and the reasoning behind each decision, is in [docs/plans/2026-09-engine-review-and-roadmap.md](./docs/plans/2026-09-engine-review-and-roadmap.md); micro-benchmarks live in `Ion/Ion.Benchmarks`.

- [x] **Core**
  - [x] Ordered schedule of steps, validated at build, printable (`--Ion:PrintSchedule=true`)
  - [x] Compile-time schedule from the source generator, with clean stack traces
  - [x] Typed, unboxed event channels
  - [x] Coroutines, asset caching and hot reload, per-game storage
  - [x] .NET 10, NativeAOT-clean
- [ ] **Configuration and setup**
  - [x] ASP.NET Core-style builder, modules that pull in their dependencies
  - [ ] Options bound through the configuration-binding generator in every module, with `[OptionsValidator]`
  - [ ] A `new`-based composition root (no reflection at startup)
  - [ ] Registering and scheduling a system in one call
- [ ] **Graphics**
  - [x] RHI with Vulkan and OpenGL ES backends, headless and offscreen rendering
  - [x] Build-time shaders (GLSL to SPIR-V and GLSL ES)
  - [x] 2D sprite batch, render targets, text
  - [x] GPU compute (particles sample)
  - [ ] Even frame pacing with VSync on Vulkan (`VK_KHR_present_wait`)
  - [ ] C# resource layouts generated from shader reflection
- [x] **3D**
  - [x] PBR materials, glTF 2.0 models, skybox and image-based ambient
  - [x] Cascaded shadow maps, MSAA, HDR and post-processing
  - [x] Skinned meshes and skeletal animation
- [ ] **ECS** (Arch 2.1)
  - [x] Transforms and hierarchy, `[Query]` steps, parallel queries, commands
  - [x] 2D and 3D render extraction, inherited visibility
  - [x] Saving and loading worlds, scene world files and prefabs
  - [x] Transform interpolation between fixed steps (3D)
  - [ ] Transform interpolation for 2D transforms
- [ ] **Physics**
  - [x] 2D on Box2D v3, 3D on BepuPhysics v2
  - [x] Compound bodies, bodies on child entities, 3D triangle-mesh colliders
  - [ ] 2D chain and segment shapes
  - [ ] 3D joint motors and limits
  - [ ] Shape casts
  - [ ] Box2D natives built without FMA on CI, for lockstep across architectures
- [x] **Audio**
  - [x] Engine-owned mixer on OpenAL Soft
  - [x] Positional audio and streamed music
- [x] **Input**
  - [x] Keyboard, mouse, gamepad and touch; recorded input
  - [x] IME composition
- [ ] **UI**
  - [x] Immediate-mode UI with focus navigation, inspectable over `IUiTree`
  - [x] Text selection, clipboard, multi-line text areas, on-screen keyboard
  - [x] Dear ImGui module
  - [ ] Flex shrink
  - [ ] Drag-to-scroll gestures and nested scroll views that follow the focus
  - [ ] Web-based UI framework
- [ ] **Web server**
  - [x] HTTP/1.1 and WebSocket server with generated routes
  - [x] Companion apps (phone controller sample)
  - [ ] TLS, HTTP/2 and compression
  - [ ] Streamed bodies and server-sent events
  - [ ] Route constraints and scene-scoped endpoints
- [ ] **Networking**
  - [x] Replicated components with delta encoding, typed network messages
  - [x] LiteNetLib (UDP) and WebSocket transports
  - [x] Client prediction, lag compensation, whole-schedule rollback
  - [x] Replication in scene worlds
  - [ ] Clock-rate nudging
  - [ ] Grid interest management and bandwidth-aware snapshot prioritization
  - [ ] NAT punch-through
- [ ] **Platforms**
  - [x] Windows, Linux and macOS publishing presets (`ion publish`)
  - [x] R36S (ArkOS) preset, Android and iOS heads
  - [ ] Verified on R36S, Android and iPad hardware
  - [ ] Scaled views for fixed-size layouts on small and phone screens
  - [ ] Signing and store packaging
  - [ ] Browser target
- [ ] **Tooling**
  - [x] Remote protocol, `ion` CLI, MCP server and templates
  - [x] Metrics: frame profiler, Chrome trace and Tracy export, frame log, overlay
  - [x] Golden-image and replay tests for the samples
  - [ ] Documentation site generated from the XML docs
  - [ ] Hot-reload results on the remote protocol
  - [ ] NativeAOT build of the `ion` tool

## Contributing

Feel free to check out the samples and open any issues or pull requests. If you have any questions, feel free to ask in the discussions tab.

## Examples

Check out the Breakout ECS example for a simple game using the Ion Engine (on the ECS module: built-in transforms and sprites, the sprite extraction, `Commands` and `[Query]` steps, and the 2D physics module), and `Ion.Examples.Quad` for the smallest app on the Silk.NET stack (a textured quad through the RHI; `--Ion:Headless=true --Quad:Frames=60 --Quad:Screenshot=quad.png` renders offscreen and saves a PNG). `Ion.Examples.Sprites100k` is the sprite batch stress test (100,000 moving sprites across 16 textures, one draw call per texture; `--Sprites:Count=N`, `--Sprites:Frames=N`). `Ion.Examples.Particles` simulates 65,536 particles in a compute shader and draws them from the same GPU buffer (`--Particles:Count=N`). `Ion.Examples.Marbles` rolls marbles on a terrain that is one mesh, drawn and collided against as a 3D triangle-mesh collider (`--Marbles:Count=N`). `Ion.Examples.Puppet` plays a skinned glTF character's clips, cross-fades between them and walks it in a circle. `Ion.Examples.Shadows` shows cascaded shadow maps down a 150-unit avenue (keys 1 to 4 set the cascades, C tints them). Every sample renders headless with `--Ion:Headless=true --Ion:Headless:Render=true`, and the `Ion.Examples.*.Tests` projects compare their frames with golden images.
Web: `Ion.Examples.Companion` is a paddle game that serves a phone controller page; each phone becomes a virtual gamepad over a WebSocket endpoint (`dotnet run`, then open `http://127.0.0.1:15780/`).
Networking: `Ion.Examples.Breakout.Net` is Breakout with a server simulating balls, blocks and paddles on the physics module and clients drawing the replicated state and predicting their own paddle (a listen server by default; `--Ion:Headless=true --Ion:Network:Mode=Server` for a dedicated server, `--Ion:Network:Mode=Client` to join); its tests run a headless server and client in one process over the loopback transport and over UDP and check that the client converges.
UI: `Ion.Examples.Menu` is a main menu with an options screen (toggle, slider, list, text input) on the UI module, driven by mouse, keyboard or gamepad; its tests drive it through `IUiTree` only.
3D, both on the ECS module and its 3D extraction: `Ion.Examples.Cubes` animates 1,000 instanced cube entities in two materials with a `[Query]` step (shadows, an orbiting camera entity, a HUD drawn on top; `--Cubes:Frames=N --Cubes:Screenshot=cubes.png`) and `Ion.Examples.Model` spawns a glTF 2.0 model (Microsoft's CC0 Avocado) as entities with PBR materials, point lights and a skybox (`--Model:Frames=N --Model:Screenshot=model.png`). The immediate-mode API they used before (`IRenderer3D.Submit`, `Draw`, `SetCamera`, `AddLight`) is shown in the 3D section above.

![Breakout ECS Screenshot](./breakout-physics-debug.png)

----

## License
Ion Engine is [MIT licensed](./LICENSE).
