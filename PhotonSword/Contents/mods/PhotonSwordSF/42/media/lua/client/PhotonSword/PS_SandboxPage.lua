-- Photon Sword's sandbox page, split into titled sections by Style Framework (SF.addSandboxSection, through
-- PS.addSandboxSection).

require "PhotonSword/PS_Core"
local PS = PhotonSword

PS.addSandboxSection(10, "PhotonSword_General",
    "^PhotonSword%.BatteryLifeHours$", "^PhotonSword%.DamageMultiplier$", "^PhotonSword%.ExtinguishWhileRunning$",
    "^PhotonSword%.ExtinguishWhileSneaking$", "^PhotonSword%.CrystalSpawnChance$", "^PhotonSword%.SurvivorZombie")
PS.addSandboxSection(20, "PhotonSword_Cutting", "^PhotonSword%.Cut")
PS.addSandboxSection(30, "PhotonSword_Deflect", "^PhotonSword%.Deflect", "^PhotonSword%.Soak")
PS.addSandboxSection(40, "PhotonSword_Block", "^PhotonSword%.Block", "^PhotonSword%.NpcBlockChance$",
    "^PhotonSword%.NpcVsNpcBlockChance$")
PS.addSandboxSection(50, "PhotonSword_Npcs", "^PhotonSword%.NpcSpawnChance$", "^PhotonSword%.NpcBladeColor$")
PS.addSandboxSection(60, "PhotonSword_Powers", "^PhotonSword%.PowersKnown$", "^PhotonSword%.HoloSpawnChance$",
    "^PhotonSword%.Push", "^PhotonSword%.Pull", "^PhotonSword%.Throw", "^PhotonSword%.Grip", "^PhotonSword%.Meditate",
    "^PhotonSword%.Leap", "^PhotonSword%.Rush", "^PhotonSword%.Suggestion", "^PhotonSword%.Sense", "^PhotonSword%.Storm", "^PhotonSword%.Drain", "^PhotonSword%.Fear")
