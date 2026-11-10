# GameOff2026

- This is a Godot **4.7** project (GDScript, GL Compatibility renderer). Use Godot 4.7 APIs and behavior; do not assume 4.3 or older.
- The Godot installed at `C:\Users\willi\AppData\Local\Programs\Godot\godot4.exe` is 4.3, so headless runs with it do not reproduce 4.7 behavior. Do not treat results from it as proof that something works in 4.7; say so when it is used.
- Character logic lives in `Scripts/BaseGame/Characters/PlayerCharacter.gd`; Warrior and Guardian scenes inherit `Scenes/BaseGame/Characters/Default.tscn`.
- Scenes and scripts are organized into three top-level areas, each mirrored under `Scenes/` and `Scripts/`: `BaseGame` (platformer: Game, Characters, Objects, UI), `Management` (Management Mode, Economy autoload, UI), and `Minigame` (Wisp minigame: Characters, Objects, Cinematics).
