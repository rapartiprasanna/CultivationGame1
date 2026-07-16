**Cultivation Progression & Combat Math Manifesto**

**1. Cultivation Level Data Structure**

Cultivation progression is split into **two distinct integer attributes** rather than a single float or string. This avoids floating-point mathematical errors, simplifies AI branching logic, and allows for clean UI formatting.

**Technical Implementation (Godot 4 GDScript)**

**gdscript**

```
# Define the Major Realms using an Enum for clean indexing
enum MajorRealm {
    MORTAL = 0,
    QI_GATHERING = 1,
    FOUNDATION_ESTABLISHMENT = 2,
    CORE_FORMATION = 3,
    NASCENT_SOUL = 4,
    SPIRIT_TRANSFORMATION = 5,
    VOID_REFINEMENT = 6,
    BODY_INTEGRATION = 7,
    MAHAYANA = 8,
    TRUE_IMMORTAL = 9
}

@export var major_level: MajorRealm = MajorRealm.QI_GATHERING
@export var minor_level: int = 1 # Scales strictly from 1 to 10

```

Use code with caution.

**UI Representation Wrapper**

**gdscript**

```
func get_cultivation_title() -> String:
    if major_level == MajorRealm.MORTAL:
        return "Mortal"
        
    var realm_name: String = MajorRealm.keys()[major_level].capitalize()
    var sub_tier: String = ""
    
    match minor_level:
        1, 2, 3: sub_tier = "Low"
        4, 5, 6: sub_tier = "Mid"
        7, 8, 9: sub_tier = "High"
        10: sub_tier = "Peak"
        
    return "%s - %s Stage" % [realm_name, sub_tier]
# Example Outputs: "Qi Gathering - Peak Stage", "Foundation Establishment - Low Stage"

```

Use code with caution.

---

**2. Geometric Stat & Power Scaling Blueprint**

To allow the classic "fighting above your weight class" trope, the scaling uses a **controlled geometric step methodology** instead of unmanageable exponential leaps. A player with peak stats of a lower realm equipped with excellent techniques, gear, or treasures can realistically survive and out-strategize a low-tier opponent from the immediate next realm.

**Progression Curve Table**


|                              |             |             |                        |                        |                |                      |                               |
| ---------------------------- | ----------- | ----------- | ---------------------- | ---------------------- | -------------- | -------------------- | ----------------------------- |
| Realm                        | Major Level | Minor Level | Attribute Stats (Base) | Minor Growth per Level | Target HP Pool | Target Weapon Attack | Expected Combat Damage        |
| **Mortal**                   | 0           | —           | 5                      | —                      | ~50            | 5                    | Tens (5 - 10)                 |
| **Qi Gathering**             | 1           | 1 - 10      | 10 - 19                | +1                     | 100 - 400      | 10-30                | Hundreds (50-150)             |
| **Foundation Establishment** | 2           | 1 - 10      | 30 - 48                | +2                     | 1500 - 4000    | 100 - 250            | Thousands (500 - 2500)        |
| **Core Formation**           | 3           | 1 - 10      | 80 - 116               | +4                     | 20k - 60k      | 1200 - 3500          | Tens of Thousands (10k - 50k) |
| **Nascent Soul**             | 4           | 1 - 10      | 200 - 272              | +8                     | 500k - 2M      | 25000 - 80000        | Millions (200k - 1M)          |


**Automated Stat Scaler Node**

**gdscript**

```
class_name CultivationScaler
extends RefCounted

static func get_realm_base_start(major: int) -> int:
    match major:
        0: return 5
        1: return 10
        2: return 30
        3: return 80
        4: return 200
        _: return 500

static func get_realm_minor_growth(major: int) -> int:
    match major:
        0: return 0
        1: return 1
        2: return 2
        3: return 4
        4: return 8
        _: return 16

static func calculate_base_stat(major: int, minor: int) -> int:
    if major == 0: return get_realm_base_start(0)
    var base_start: int = get_realm_base_start(major)
    var growth_rate: int = get_realm_minor_growth(major)
    var minor_bonus: int = (minor - 1) * growth_rate
    return base_start + minor_bonus

```



---

**3. Revised Mitigation & Multi-Layered Damage Architecture**

*Architectural Correction*: The previous formula had a major structural flaw (`0 if not blocking`), rendering passive protection attributes completely useless unless an active block was running. Furthermore, equal stats over-mitigated damage.

The updated formula separates mitigation into **Passive Defense Ratios** and **Active Status Modifiers** while properly handling damage numbers scaling into the millions.

**The Rule Paradigm**

1. **Close Matchups**: When the attacker's power and the defender's defense are close, passive mitigation should drop significantly, letting close to 100% of the raw damage through.
2. **Extreme Gaps**: When a high-tier entity attacks a weak one, defense attributes naturally absorb a massive percentage of incoming damage, shrinking it down to a tiny fraction (but never a flat 0 or 1 flat damage).
3. **Tactical Synergy**: Actively blocking introduces a supplementary layer of mitigation which attackers can specifically bypass using armor-penetration properties.

**Mathematical Formulation Process**

**text**

```
[1. Generate Raw Base Damage]
base_damage = attack_points × technique_power × (1 + attack_stat × 0.05)
raw_damage  = base_damage × rng(0.85 … 1.15)

[2. Process Passive Diminishing Returns Mitigation]
passive_mitigation = 1 - (attack_stat / (attack_stat + (physique_or_warding × 0.5)))
# Example: If attack_stat == physique, passive_mitigation is ~33%, letting 67% damage pass.
# Example: If physique is 10x larger than attack_stat, passive_mitigation climbs naturally to ~83%.

[3. Process Active Defenses & Penetration counters]
if character_is_blocking:
    block_mitigation = base_block_factor × (1 - attacker_penetration)
    final_mitigation = passive_mitigation + block_mitigation
else:
    final_mitigation = passive_mitigation

[4. Compute Final Damage Receipt]
final_damage = max(1, round(raw_damage × (1 - clamp(final_mitigation, 0, 0.95))))

```

