# Ion

A small, schedule-based game engine for C# and .NET 10. Setup looks like ASP.NET Core: register modules and systems on a
builder, then run the game. Game code is plain classes whose attributed methods are steps of the game loop.

Start from a template:

```sh
dotnet new install Ion.Templates
dotnet new ion-2d -n MyGame        # also ion-3d and ion-ecs
dotnet run --project MyGame/MyGame
```

Or add the engine to a project:

```sh
dotnet add package IonEngine
```

```csharp
using Ion;

var builder = IonApplication.CreateBuilder(args);
builder.AddIon().AddSystem<PaddleSystem>();

using var game = builder.Build();
game.UseIon().UseSystem<PaddleSystem>();
game.Run();
```

`IonEngine` is the engine with 2D and 3D rendering, audio, input, assets and scenes. The namespace is `Ion`. Modules such as
`Ion.Extensions.Ecs`, `Ion.Extensions.Physics2D`, `Ion.Extensions.UI` and `Ion.Extensions.Networking` are separate packages.
`Ion.Testing` runs games headless in tests, and `Ion.Tools` is the `ion` command line. Use the same version of every Ion
package.

- [Documentation](https://jimbuck.github.io/Ion/)
- [Which package does what](https://jimbuck.github.io/Ion/reference/module-map/)
- [Source, issues and releases](https://github.com/jimbuck/Ion)
