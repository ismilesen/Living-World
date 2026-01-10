# Living World: LLM-Driven NPCs

Our project is a small-scale, top-down simulation of a dynamic world populated by NPCs and enemy NPCs. We are working with this format due to time constraints but in reality the functionality of our project can be implemented into any game with their relative unique styles. Each character is controlled by a Behavior Tree (BT) that determines its decisions and actions like most games, while a Large Language Model (LLM) generates personalized, context-aware dialogue. This pairing allows the NPCs to not only act in a purposeful way but also speak about their actions, environment, and the player’s influence in ways that are not scripted in advance. We want to update relationships, game states and NPC’s states/behaviors by speaking to them and having them respond to these updates/changes with LLM’s keeping it unique and alive. The goal is to create the illusion of life: a small interactive space where the player can watch and influence believable characters. NPCs will follow routines, respond to the player, and alter their behavior based on changing world conditions. Player actions such as helping, harming, or ignoring certain NPCs will have persistent effects on the world, such as shifting faction alliances, changing daily schedules, or redistributing resources. Yet due to time constraints we cannot build a fully fleshed-out game, rather we will focus on a prototype slice of a living world, demonstrating the coherence and reactivity that emerge when deterministic decision-making and generative dialogue are combined. If we solve even a piece of the puzzle of implementing LLM’s into game functionality then our mission is complete and the future possibilities can be explored.

To develop the prototype, we will begin in Week 1 by creating a small 2D top-down map in Godot or Unity with basic navigation, collision detection, and movement systems. At the same time, we will implement a set of reusable Behavior Tree (BT) nodes for actions such as idling, walking, working, talking, attacking, and fleeing, along with a central State Manager to track NPC states, relationships, and world events. We will introduce 2–3 civilian NPC types with distinct routines and 1–2 enemy NPC types with patrol, chase, and retreat behaviors, ensuring that BT state changes trigger events for dialogue generation. Weeks 2–3 will also see the integration of our Large Language Model (LLM) dialogue system, starting with the OpenAI API for rapid testing and later experimenting with Ollama for local inference. We have chosen the specific game engine because it supposedly will make this process more seamless. A Dialogue Manager will be implemented to compile NPC role, personality, BT state, and relevant events into structured prompts for the LLM, with the resulting responses displayed in-game. In Week 3, we will add player movement and interaction systems, enabling the player’s actions to influence world state and NPC behavior, and we will fine-tune prompts for personality consistency. The final stage will involve testing and capturing emergent scenarios, such as a guard warning the player or a shopkeeper reacting to theft, followed by polishing the presentation for delivery.

A specific test we want to play out is speaking to a guard in the village after curfew and see what kind of unique outcomes and changes we can generate based on our responses and the responses of the LLM. The guard will be following its behavior tree and we will try to manipulate it.

Response to Reviews:
“It doesn't seem very clear what the context for this AI is. The world this AI is living in has to be explained a little more.” 

The setting doesn't actually matter versus figuring out how to implement these functions behind the scenes. We want to implement this idea into all games everywhere as long as it adds depth and fun. However, that being said, our simulation will take place in a small medieval-fantasy village surrounded by a wilderness zone. NPCs include townsfolk with daily routines (shopkeeper, guard, farmer) and enemy NPCs in the wilds (bandits, creatures). The player can move between the village and surrounding areas, triggering NPC reactions based on proximity, reputation, and faction relationships. However we may even scale down this prototype depending on how time consuming it is. 


## Features
- Dynamic LLM-powered NPC dialogue
- Memory and world-state-aware responses
- Behavior-tree-driven characters
- Modular Godot scripts (DialogueUI, ChatUI, LLM autoload)

## Stack
- Godot 4.x
- Ollama (local LLM API)
- JSON/HTTP-based integration

## Vision
Toward immersive, adaptive NPCs that react naturally to player actions and world events.
