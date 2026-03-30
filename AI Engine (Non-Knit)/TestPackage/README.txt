TestPackage — optional Studio tests for the AI Engine
=====================================================

This folder is self-contained. Removing it does not break the rest of the engine,
except you must also remove the small CombatConfig hook (see below).

How to delete (strip tests from a shipping project)
---------------------------------------------------
1. Delete the entire TestPackage folder under each engine variant you use, e.g.
     .../AI Engine (Knit)/TestPackage/
     .../AI Engine (Non-Knit)/TestPackage/

2. In BOTH variants, open Packages/Combat/CombatConfig.luau and delete the block
   marked with "[TestPackage]" (functions _TestRegisterClass and
   _TestUnregisterClass and the comment above them).

3. Nothing else in Modules/ or Packages/ references TestPackage.

Running tests
-------------
Play in Roblox Studio with this folder parented under the same tree as Modules/
(Engine root contains Modules, Packages, Characters, TestPackage, …).
The runner is init.server.luau inside TestPackage; it only runs when IsStudio().
