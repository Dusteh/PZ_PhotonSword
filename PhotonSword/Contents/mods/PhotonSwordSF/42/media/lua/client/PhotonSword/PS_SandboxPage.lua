-- Photon Sword's sandbox page, split into titled sections by Style Framework (SF.addSandboxSection, through
-- PS.addSandboxSection).

require "PhotonSword/PS_Core"
local PS = PhotonSword

PS.addSandboxSection(10, "PhotonSword_General",
    "^PhotonSword%.BatteryLifeHours$", "^PhotonSword%.DamageMultiplier$", "^PhotonSword%.NoWornItemDamage$",
    "^PhotonSword%.ExtinguishWhileRunning$",
    "^PhotonSword%.ExtinguishWhileSneaking$", "^PhotonSword%.CrystalSpawnChance$", "^PhotonSword%.SurvivorZombie")
PS.addSandboxSection(20, "PhotonSword_Cutting", "^PhotonSword%.Cut")
PS.addSandboxSection(30, "PhotonSword_Deflect", "^PhotonSword%.Deflect", "^PhotonSword%.Soak")
PS.addSandboxSection(40, "PhotonSword_Block", "^PhotonSword%.Block", "^PhotonSword%.NpcBlockChance$",
    "^PhotonSword%.NpcVsNpcBlockChance$")
PS.addSandboxSection(50, "PhotonSword_Npcs", "^PhotonSword%.NpcSpawnChance$", "^PhotonSword%.NpcBladeColor$",
    "^PhotonSword%.NpcPowerChance$", "^PhotonSword%.NpcApplyFactions$")
PS.addSandboxSection(60, "PhotonSword_Powers", "^PhotonSword%.PowersKnown$", "^PhotonSword%.HoloSpawnChance$")
PS.addSandboxSection(70, "PhotonSword_Push", "^PhotonSword%.Push")
PS.addSandboxSection(80, "PhotonSword_Pull", "^PhotonSword%.Pull")
PS.addSandboxSection(90, "PhotonSword_Throw", "^PhotonSword%.Throw")
PS.addSandboxSection(100, "PhotonSword_Grip", "^PhotonSword%.Grip")
PS.addSandboxSection(110, "PhotonSword_Meditate", "^PhotonSword%.Meditate")
PS.addSandboxSection(120, "PhotonSword_Leap", "^PhotonSword%.Leap")
PS.addSandboxSection(130, "PhotonSword_Rush", "^PhotonSword%.Rush")
PS.addSandboxSection(140, "PhotonSword_Suggestion", "^PhotonSword%.Suggestion")
PS.addSandboxSection(150, "PhotonSword_Sense", "^PhotonSword%.Sense")
PS.addSandboxSection(160, "PhotonSword_Storm", "^PhotonSword%.Storm")
PS.addSandboxSection(170, "PhotonSword_Drain", "^PhotonSword%.Drain")
PS.addSandboxSection(180, "PhotonSword_Fear", "^PhotonSword%.Fear")
PS.addSandboxSection(190, "PhotonSword_Shrine", "^PhotonSword%.Shrine")
PS.addSandboxSection(200, "PhotonSword_Rituals", "^PhotonSword%.Ritual")
