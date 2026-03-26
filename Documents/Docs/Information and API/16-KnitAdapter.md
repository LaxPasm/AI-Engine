# 16 - KnitAdapter

> **Source**: `ServerScriptService/AI Engine/KnitAdapter.luau`

KnitAdapter is a server-side bridge that exposes the framework-agnostic `AIService` as a [Knit](https://github.com/Sleitnick/rbxts-knit) service. This allows other parts of a Knit-based game to interact with the AI Engine via `Knit.GetService("AIService")`.

### How it works
The `KnitAdapter` wraps the internal `AIService` module and delegates all calls to it. During `KnitInit`, it calls `InternalAIService:Init()` and establishes the required remote connections.

```lua
local AIService = Knit.CreateService({
	Name = "AIService",
	Client = {
		Spawned = Knit.CreateSignal(),
	},
})

-- Example API Delegation
function AIService:SpawnAI(Character, Position, TruePosition, Args)
	return InternalAIService:SpawnAI(Character, Position, TruePosition, Args)
end
```

### Purpose
The AI Engine itself is designed to be standalone and can be used without any third-party frameworks. `KnitAdapter` provides the necessary integration layer for games that rely on the Knit architecture.
