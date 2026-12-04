import Foundation

/// A built-in recipe. `data` holds bytes 16–49 of the tag as hex (spaces are ignored).
struct RoastProfile: Identifiable, Hashable {
    let id: Int
    let name: String
    let data: String

    /// File-name friendly version of the name, e.g. "roast-universal-light-50gr-6dl".
    var slug: String {
        var result = ""
        var lastWasHyphen = false
        for scalar in name.lowercased().unicodeScalars {
            if scalar.isASCII, CharacterSet.alphanumerics.contains(scalar) {
                result.unicodeScalars.append(scalar)
                lastWasHyphen = false
            } else if !lastWasHyphen, !result.isEmpty {
                result.append("-")
                lastWasHyphen = true
            }
        }
        return result.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}

struct ProfileGroup: Identifiable {
    let title: String
    let profiles: [RoastProfile]
    var id: String { title }
}

/// The profile library from the original app (VerdeNFC 1.0.17).
/// ID ranges: 1–40 farmer coffees, 41–60 roast only, 81–90 grind & brew, 91–99 maintenance.
enum ProfileLibrary {
    static let all: [RoastProfile] = [
        RoastProfile(id: 1, name: "Ricardo Tavares/Brazil (50gr/6dl)", data: "AAA0504B05 AAAA414678 AAB4414B05 AAB4414B96 375A5A2D 23 01 1E 000601 891A 0000"),
        RoastProfile(id: 2, name: "Ricardo Tavares/Brazil (80gr/9dl)", data: "AAB84B4B00 AAB832465A AAB64B5A00 AAB6324664 3C465A2D 32 01 1E 000501 5DFD 0005"),
        RoastProfile(id: 3, name: "Flor de Corazon/Mexico (55gr/6dl)", data: "AAB4324B00 AAB4324650 AAAE325A00 AAAE32465A 3C465A2D 23 01 0F 000501 ED37 0003"),
        RoastProfile(id: 4, name: "Flor de Corazon/Mexico (80gr/9dl)", data: "AAB44B4B00 AAB4324655 AAB44B5A00 AAB432465F 3C465A2D 32 01 1E 000501 2C78 0001"),
        RoastProfile(id: 5, name: "Ocean College/Costa Rica (84gr/9dl)", data: "AAB84B4B00 AAB832465A AAB64B5A00 AAB6324664 3C465A2D 32 01 1E 000501 F205 0005"),
        RoastProfile(id: 6, name: "Luis Alberto/Nicaragua (80gr/9dl)", data: "AAB84B4B00 AAB832465A AAB64B5A00 AAB6324664 3C465A2D 32 01 1E 000501 49C9 0005"),
        RoastProfile(id: 7, name: "Alfaro Family/El Salvador (80gr/9dl)", data: "AAB04B5A05 AAB0415078 AAB4415A05 AAB4415050 37465A50 32 01 1E 000601 3F40 0005"),
        RoastProfile(id: 8, name: "Surprise 1 (80gr/9dl)", data: "AAB84B4B00 AAB832465F AAB64B5A00 AAB632465A 3C465A2D 32 01 1E 000501 9D29 0005"),
        RoastProfile(id: 9, name: "Wallace Family/Colombia (50gr/6dl)", data: "AAB0644B05 AAB0414678 AABA5F5A05 AABA41463C 376E5A2D 23 01 1E 000601 71AC 0000"),
        RoastProfile(id: 10, name: "Wallace Family/Colombia (80gr/9dl)", data: "AAB64B4B00 AAB632464B AAB44B5A00 AAB4324664 3C465A2D 32 01 1E 000501 F066 0005"),
        RoastProfile(id: 11, name: "Wallace Family/Colombia alt (80gr/9dl)", data: "AAB64C4B00 AAB638464E AAB64C5A00 AAB6334664 3C465A2D 32 01 1E 000501 B282 0005"),
        RoastProfile(id: 12, name: "Tavares Night roast/brew (10h/80gr/9dl)", data: "AAB84B4B00 AAB832465A AAB64B5A00 AAB6324664 3C465A2D 32 01 2D 000501 CCFE 0258"),
        RoastProfile(id: 13, name: "Coffee Changer Badge", data: "AA96644B05 AA96413278 AAA25F5005 AAB6414696 376E5A2D 23 01 0F 000601 AB13 0000"),

        RoastProfile(id: 41, name: "Roast: universal, light (50gr/6dl)", data: "AAB94B3205 AAB94B325A AAB94B3205 AAB94B3232 3C463250 32 02 1E 000601 5D03 000A"),
        RoastProfile(id: 42, name: "Roast: universal, medium (50gr/6dl)", data: "AA645A3205 AA9632327D AAB4463C05 AAC0323C78 376E3C2D 23 02 0F 000601 F501 000A"),
        RoastProfile(id: 43, name: "Roast: universal, dark (50gr/6dl)", data: "AA645A3205 AA9632327D AAB4463C05 AAC0323C96 376E3C2D 23 02 0F 000601 8312 000A"),
        RoastProfile(id: 44, name: "Roast: Alfaro Family (80gr/9dl)", data: "AAAE4B5A05 AAAE415078 AAB4415A05 AAB4415050 37465A50 23 02 0F 000601 6113 0000"),
        // Had a duplicate ID (44) in the original app; moved to 52 so the picker can tell them apart.
        RoastProfile(id: 52, name: "Roast: universal (80gr/1L)", data: "AAB24B4B00 AAB2324678 AAB54B5A00 AAB5324655 3C465A2D 32 02 1E 000501 7903 0005"),
        RoastProfile(id: 45, name: "Roast: postcard (50gr/6dl)", data: "AAA0644B05 AAA0414658 AAB25FF005 AAB241468C 376E5A2D 23 02 0F 000601 9D11 0001"),
        RoastProfile(id: 46, name: "Roast: The Wave (50gr/6dl)", data: "AAA0644B05 AAA0414655 AAB25F5005 AAB2414687 375A5A2D 23 02 0F 000601 740F 0001"),
        RoastProfile(id: 47, name: "Roast: Flash Pump (80gr/9dl)", data: "AAAA644B00 AAB8414664 AAB4414600 AAB4414655 3C463C50 3C 02 3C 000501 1E10 0007"),
        RoastProfile(id: 48, name: "Roast: Ojo de Aqua (80gr/9dl)", data: "AAB44B4B05 AAB44B465F AAB24B4B05 AAB24B4687 373C4650 32 02 3C 000601 6A13 0007"),
        RoastProfile(id: 49, name: "Roast: Monpaka (80gr/9dl)", data: "AAAA644B00 AAB4414696 AAB2415A00 AAB041465F 3C5A5A2D 23 02 0F 000501 EB10 0000"),
        RoastProfile(id: 50, name: "Roast: Flor de Corazon (80gr/9dl)", data: "AA92644B05 AA92414678 AAAC5F5005 AAB23C4696 37465A2D 23 02 0F 000601 E401 0001"),
        RoastProfile(id: 51, name: "Roast: Ricardo Tavares (80gr/9dl)", data: "AAA0644B05 AAA0414655 AAB25F5005 AAB2414687 37465A2D 23 03 0F 000601 1E12 0000"),

        RoastProfile(id: 81, name: "Grind & Brew (20/50gr)", data: "AAB44B4B00 AAB432464B AAAE4B5A00 AAAE32465A 3C6E5A14 14 05 2D 000501 4A01 0000"),
        RoastProfile(id: 82, name: "Grind & Brew (80gr)", data: "AAB0644B05 AAB0414678 AABA5F5A05 AABA41463C 376E5A2D 23 05 1E 000601 AB08 0000"),
        RoastProfile(id: 83, name: "Brew only (70C)", data: "AAAA644B00 AAB8414664 AAB2415A00 AAB0414655 3C465A2D 23 06 0F 000501 A602 0000"),
        RoastProfile(id: 84, name: "Brew only (90C)", data: "AA41644B05 AA4B413278 AA565F5005 AA5D414696 37375A2D 23 06 0F 000601 2BF2 0000"),
        RoastProfile(id: 85, name: "Grind only", data: "AAB24B4B00 AAB2324678 AAB54B5A00 AAB5324655 3C465A2D 32 04 1E 000501 1A02 0005"),

        RoastProfile(id: 97, name: "Descale brew system", data: "AAB44B4B05 AAB44B465F AAB24B5005 AAB24B4687 37465A2D 23 13 2D 000601 7F56 0007"),
        RoastProfile(id: 98, name: "Clean grinder", data: "AAB44B4B00 AAB432464E AAB44B5A99 AAB4324666 3C465A2D 32 12 1E 000501 8D5E 0005"),
        RoastProfile(id: 99, name: "Reset air filter counter", data: "AA96644B05 AA96413278 AAAC5F5005 AAB6414696 376E5A2D 23 0F 0F 000601 8D7C 0000"),
    ]

    static let groups: [ProfileGroup] = [
        ProfileGroup(title: "Farmer coffees · roast, grind & brew", profiles: all.filter { (1...40).contains($0.id) }),
        ProfileGroup(title: "Roast only", profiles: all.filter { (41...60).contains($0.id) }.sorted { $0.id < $1.id }),
        ProfileGroup(title: "Grind & brew", profiles: all.filter { (81...90).contains($0.id) }),
        ProfileGroup(title: "Maintenance", profiles: all.filter { (91...99).contains($0.id) }),
    ]

    static func profile(id: Int) -> RoastProfile? {
        all.first { $0.id == id }
    }
}
