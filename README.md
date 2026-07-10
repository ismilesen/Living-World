# Living World: LLM-Driven NPCs (v3 — 3D Prototype)

Our project is a 3D simulation of a dynamic living world populated by NPCs, enemy NPCs, and a player who can alter the state of everything around them. The format is intentionally small-scale, but the core concept can be applied to any game in any style — what we are building is the integration layer, not the game itself. Each character is driven by a Behavior Tree (BT) that governs their decisions and actions, while a Large Language Model (LLM) generates personalized, context-aware dialogue grounded in real game state. This combination allows NPCs to not only act with purpose but to speak about what is actually happening in the world — what the player just did, who was killed, what crimes were committed — in ways that are never scripted in advance.

The goal is the same as it has always been: create the illusion of a living world. What changed in this version is the depth of the pipeline feeding that illusion. The LLM is no longer just a personality wrapper. It now receives a structured snapshot of the game on every call — active world flags, a timestamped event log, the player's reputation score, the NPC's current behavioral state, and the recent conversation history. The model's job is to give that world a voice. The game engine's job is to give the model the truth.

---

## What Was Built

The simulation takes place in a low-poly medieval-fantasy village. The setting was chosen to keep scope manageable, but the architecture underneath it is the real deliverable. The world contains a guard who patrols the village, a merchant who wanders near her stall, and a bandit who operates in the wilderness. At the north end of the main path sits a concrete research lab with an interactable terminal inside.

When the player accesses the terminal, two flags are written to a global State autoload: `lab_looted` and `player_wanted`. A timestamped event is appended to a persistent event log. The terminal screen changes from cyan to red and cannot be triggered again. From that moment forward, every NPC in the world knows what happened — not because we scripted individual reactions, but because the LLM prompt builder reads from the same State object that the terminal wrote to.

The guard's behavior tree shifts from PATROL → ALERT → CHASE → ATTACK depending on whether the player is wanted and whether the player resists when confronted. The bandit has a separate CHASE_MERCHANT → ATTACK_MERCHANT branch for targeting civilians, and flees from the guard. The merchant reacts to being attacked by fleeing in the opposite direction. All deaths and major events are logged. The player can fight back using a melee attack, can die and respawn with `player_wanted` cleared (simulating arrest), and their reputation score rises or falls with each decision.

Health bars float above every character as billboard meshes, appearing only when a character is damaged and shifting from green to yellow to red. The player's HP is shown in a persistent HUD label.

---

## The LLM Pipeline

The most important part of this version is largely invisible. The `_format_prompt()` function in `llm.gd` assembles the LLM prompt from five layers every time any NPC speaks: world state flags pulled directly from the State autoload, the last four events from the event log translated into plain English sentences, a reputation note if the player has crossed a meaningful threshold, NPC-specific stats, and recent conversation history. Each NPC does not manually curate what the model should know — the pipeline reads the live game state automatically.

This means an NPC's dialogue is always grounded in what actually happened, not in what a designer anticipated might happen. If the guard was just killed and the merchant is now the only authority figure in the village, the bandit's next line of dialogue reflects that — because that event is in the log, and the log is in the prompt.

---

## A Specific Scenario

The clearest demonstration of the system: the player enters the lab, accesses the terminal, and then walks up to the guard. The guard has been patrolling peacefully. Now `player_wanted` is true and `lab_looted` is in the event log. The guard's BT moves to ALERT and eventually CHASE. The LLM generates an accusation — not a generic "halt, criminal" line, but one that references the lab break-in specifically, because that fact is in the prompt. If the player refuses to comply, the guard transitions to ATTACK_PLAYER. If the player fights back and kills the guard, that event is logged, reputation drops, and the merchant's next line of dialogue will reflect that the town's protector is gone.

---

## Stack

- **Godot 4.7** — 3D scenes, CharacterBody3D, NavigationAgent3D, Area3D interaction
- **Ollama + Mistral** — local LLM inference via HTTP
- **GDScript** — all behavior trees, state management, and LLM prompt assembly
- **State autoload** — centralized flags, event log, and reputation shared across all systems
- **Modular scripts** — `llm.gd`, `state_manager.gd`, `dialogue.gd`, `chat.gd` as autoloads

## Features

- Behavior-tree-driven NPCs with multi-state combat and social logic
- Centralized world state (flags, event log, reputation) readable by every system
- LLM prompt assembled from live game state on every NPC dialogue call
- Interactive world objects that write to global state and cascade through the simulation
- Full health, damage, death, and respawn cycle for all characters
- Local LLM inference — no cloud API required at runtime
