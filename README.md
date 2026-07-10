# QuestForge

QuestForge is a Solo RPG Quest Tracker designed to turn your everyday tasks, goals, and projects into an engaging RPG experience. By leveraging XP mechanics, urgency escalation, and momentum bonuses, QuestForge keeps you motivated and productive.

## Core Mechanics

### ⚔️ Quests
Quests are your tasks or projects. When creating a quest, you can specify:
- **Details:** Title, Description, Category, and Tags.
- **Difficulty & Priority:** Choose from 7 difficulty tiers (Trivial to Legendary) and set priority levels. Higher difficulty quests yield higher XP multipliers.
- **Objectives:** Break down your quests into smaller, actionable objectives.
- **XP Configuration:** Customize the Base XP and the XP awarded per completed objective.
- **Due Dates & Recurrence:** Set specific due dates or make quests recurring (daily, weekly, or monthly).
- **Templates:** Use predefined executive quest templates (e.g., Strategic Extraction, Risk Mitigation) to quickly forge common complex tasks.

### 🌟 XP Generation & Momentum
Completing quests and their objectives awards Experience Points (XP).
- **Daily XP:** Track your daily progress towards productivity.
- **Momentum:** Completing quests with a difficulty tier of "Easy" (Tier 2) or higher activates the Momentum Timer. For 1 hour, you gain a momentum bonus (up to +20%) on all subsequent XP earned. Stringing together completions creates a session cluster, maximizing your rewards.

### ⚠️ Overdue Behavior & Urgency Escalation
Quests with due dates will become overdue if ignored.
- **Overdue Threshold:** Quests enter the overdue state after a specified threshold (default is 3 days past the due date).
- **Urgency Escalation:** Overdue quests escalate in urgency (Low, Moderate, Critical) the longer they are left uncompleted, ensuring high-priority items don't slip through the cracks.

### 💤 Snooze & Dormancy
- **Snooze:** Temporarily hide quests from your active list by snoozing them until a future date. Supports soft and hard snoozes.
- **Dormancy:** Quests (specifically in the 'Learning' category) that see no progress for an extended period (default 7 days) automatically enter a dormant state, decluttering your active list. Progressing on an objective reactivates them.

## Navigation & Tabs

The app is divided into five main tabs to manage your workflow:

1. **Quests:** The primary dashboard for managing your Active and Overdue quests. Quests can be sorted, filtered by category, and expanded/collapsed. It also displays recently completed quests and warns you if a category has a growing backlog.
2. **Backlog:** Manage quests that are Dormant, Snoozed, or otherwise not immediately actionable. You can review and reactivate them when you have the capacity.
3. **Legend Log:** A history of your completed quests. It acts as an achievements log, showing exactly what you accomplished, the difficulty, and the XP earned (including momentum bonuses).
4. **Stats:** View your overall statistics, productivity metrics, and daily XP trends.
5. **Export / Import:** Take control of your data. Export your current state or import an existing JSON backup. All data is securely stored locally in your browser using IndexedDB.

---
*Forge your path, complete your objectives, and become a legend!*
