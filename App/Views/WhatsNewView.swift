import SwiftUI

/// Every version and what it added, plus what's coming. Shown once by itself after an update, and from the menu.
enum Changelog {
    struct Version: Identifiable {
        let number: String
        let title: String
        let items: [String]
        var id: String { number }
        /// "Version 1.1: Big Update", or "Test build 5: The very first drive" for the builds before the App Store.
        var heading: String { number.contains(".") ? "Version \(number): \(title)" : "Test build \(number): \(title)" }
    }

    /// Newest first. Add to the top for each update.
    static let versions: [Version] = [
        Version(number: "1.6", title: "Emergency Calls", items: [
            "New crash sounds: running off the road, hitting a car from behind, a head-on crash and hitting a deer each sound different now, recorded instead of a plain bang. Thanks to Mia for the idea!",
            "Emergency calls: the Fire Truck, the Police Car and the Ambulance get their own jobs. Dispatch sends you to fires, alarms, crashes and people who need help in other towns. Turn on the lights and siren, and get there fast for a fast response bonus. Thanks to Yara for the idea!",
            "Auto tow: in the Company screen, turn on Auto tow and a broken-down driver gets a tow for $300 automatically, so they keep delivering while you're away. Thanks for the idea!",
            "Türkçe radio: the dispatcher, the radio DJ and the CB truckers now speak real recorded Turkish, with four new voices. Thanks to Arda for asking!",
            "Faster Voice Pack menus: lines the voice has already said play instantly the next time, so swiping through menus you've visited before doesn't lag. Thanks to Mike!",
        ]),
        Version(number: "1.5.2", title: "Voice Pack and Turkish Fixes", items: [
            "Fixed: with the Voice Pack, swiping through menus with self-voicing no longer lags, and the three-finger tap while driving speaks again. Thanks to Mike for reporting it!",
            "Turkish everywhere: the last English lines are now in Turkish too, including What's New, the radio and CB voices, the Voice Pack messages, races and duels. Thanks to Arda for reporting it!",
            "A word about ideas: thank you for every one! Accessible Truck Simulator is a trucking game, so updates focus on trucks, roads, jobs, towns and accessibility. Planes, trains, boats and other kinds of games won't be added.",
        ]),
        Version(number: "1.5.1", title: "Places and Playlists", items: [
            "Türkçe: the whole game in Turkish, menus, driving and the tutorial, spoken with a Turkish voice. It follows your iPhone's language, or choose it for Truck Sim alone in Settings, Language, Change Language. Thanks for the idea!",
            "Places along the road: drive past schools, a college, the hospital, the library, parks, farms, orchards and a lake. The game tells you which side they're on as you pass, and school zones remind you to watch for kids. Turn it off in Settings, Places along the road. Thanks for the idea!",
            "Spotify on the truck radio: in Settings, Truck radio, choose Spotify or another music app, start your playlist, and it keeps playing under the engine while you drive. Thanks for the idea!",
            "What's around me (three-finger swipe down) now tells you about the next toll booth and the speed to slow to, the next truck stop, and the next place along the road. Thanks for the idea!",
            "Fixed: the truck stop store. A one-finger double tap now goes inside whenever you're stopped at a truck stop, even after the tank is full, and it works with VoiceOver on too. There's also a Go Inside button in the pause menu and on the screen. Thanks for reporting it!",
            "Quieter Cedar Falls: the sawmill no longer sounds like a hundred saw blades, and Settings has a new Town and background sounds slider for every town's sounds. Thanks to Thomas!",
            "Police chases: if you don't pull over for the siren, the police chase you. Stop to give up, or keep driving and the fine grows every kilometer. Lose them and you pay nothing, but crash and the fine doubles. Thanks for the idea!",
            "Four-wheel drive: the Pickup, the SUV and the Four-Wheeler can switch between two- and four-wheel drive in the pause menu (or 4 on a keyboard). Four-wheel drive grips better on dirt, rain and snow, but uses more fuel. Thanks for the idea!",
            "Company drivers: each driver is now one button. Choose it to rename them, give them a truck, answer a raise, or let them go. Thanks for the idea!",
            "The GPS (three-finger tap) and What's around me (three-finger swipe down) now tell you about weigh stations, toll booths and truck stops up to 20 kilometers ahead. Thanks for the idea!",
            "More to ride: a Dirt Bike, a Cruiser Motorcycle, a Sport Bike and an SUV with four-wheel drive, each with its own engine sound. Find them in the Garage, Cars and Bikes. Thanks for the idea!",
            "Emergency vehicles: drive a Police Car, an Ambulance or a Fire Truck. Turn on the lights and siren and traffic ahead pulls over for you. Thanks for the idea!",
            "Paint Shop: in the Garage, paint any truck, car or bike in one of 12 colors and add racing stripes, flames, a checkered flag, camouflage, lightning bolts or chrome. Upgrades still tune the engine, brakes and tires. Thanks for the idea!",
            "Every car and bike now has its own make and model, like the Vortessa GT8 sports car or the Kestrel RR1000 sport bike. They're made-up brands, since real car makers' names are trademarks. Thanks for the idea!",
            "Controller cruise control: with the automatic gearbox, click the left stick to set or cancel cruise control. Thanks for the idea!",
        ]),
        Version(number: "1.5", title: "Cars, Bikes and More", items: [
            "Self-voicing: play the whole game with VoiceOver off. Turn on Self-voicing in Settings (or in the welcome setup) and the game reads every menu by itself: swipe right and left to move, double tap to choose, swipe up and down to change a setting, and two-finger swipe left to go back. When paused, a two-finger double tap or two-finger swipe up resumes the drive. Driving works exactly as before. Thanks for the idea!",
            "The Voice Pack: a natural voice for everything the game says, made right on your phone by Kokoro. Download it once in Settings, Voice Pack (326 megabytes), then choose from nine voices, including Lewis from Dungeon Descent. It works without internet, and you can hear each voice before you pick it.",
            "Numbers and money are read more naturally: $1,250 is read as 1,250 dollars, and mph as miles per hour.",
            "New vehicles: a Family Car, a Sports Car, a Pickup, a Motorcycle and a Four-Wheeler, each with its own engine sound, speed, brakes and handling. Find them in the Garage's new Cars and Bikes tab. Thanks for the idea!",
            "Cars, bikes and four-wheelers run courier jobs: parcels, documents, pizza, flowers and medicine. Pickups also haul hay, firewood and moving boxes. They drive past weigh stations and pull up without backing into a dock, and each has its own horn.",
            "The Garage has tabs now: Trucks, Cars and Bikes, and Extras for the Horn Shop and snow chains.",
            "Controller vibration: Xbox, PlayStation and other controllers that can vibrate now rumble with the engine, the rumble strip, bumps and crashes, just like the phone. Thanks for the idea!",
            "Taxi fares for the Family Car: five passengers with plenty to say. Brake hard, rush a curve or crash and they'll complain, and it costs you. Give them a smooth ride and they tip.",
            "Street Races: in the Sports Car or on the Motorcycle, race Robo Rick in his fastest car. Find them in Online Race. Your Sports Car top speed goes on a new Game Center leaderboard.",
            "Trail Rides: three off-road dirt trails for the Four-Wheeler, with tight turns, steep hills and bumps you can feel. Beat the target time for the full prize, and try to beat your best time.",
            "New sounds made for each vehicle: wind rushing past on the bike and four-wheeler, tires squealing in fast curves and hard stops, the Sports Car's exhaust popping when you lift off, a tire chirp on hard shifts, and gravel on the trails.",
            "Six new achievements: Full Garage, Pizza Pro, Two Wheels, Five Stars, Street King and Trail Blazer.",
            "Rename your drivers in the Company screen, and new hires never share a first or last name with anyone you've already hired. Thanks for the idea!",
            "Beep volume: lane guidance, the drop-off beeps and the backup alarm have their own volume in Settings, so you can turn them up over the rain. Thanks for the idea!",
            "Quieter weather: rain, wipers, wet tires and thunder are half as loud as before, and Settings has a Weather volume slider to set it how you like.",
            "Toll booths warn you sooner when you're going fast, say the speed to slow to in miles or kilometers per hour, and count down the last stretch (500, 250 and 100 meters) telling you to slow down or that your speed is good. The three-finger GPS tap tells you about a toll booth coming up too. A couple of miles per hour over still pays. Thanks to Thomas for reporting it!",
            "Truck stop store: while your tank fills, double tap with one finger to go inside. Grab coffee or an energy drink to stay awake longer, a soda, snacks or a hot dog, or sit down in the diner for a meal that's as good as a nap. Thanks for the idea!",
            "Dispatch in Free Drive: every few minutes the dispatcher offers a quick delivery to the town just ahead, like a pizza order, groceries or flowers. Honk within 20 seconds to take it, then drive into that town to get paid. Turn it off in Settings. Thanks for the idea!",
            "Phone calls pause the drive: a call, Siri, or leaving the app pauses the game, and when you come back it tells you how to resume. Thanks for the idea!",
            "Cruise control tap can be turned off: in Settings, with joystick steering, turn off Cruise control tap if you keep setting it by accident. C or Space on a keyboard still works. Thanks for the idea!",
            "Tutorial with VoiceOver: if VoiceOver takes the three-finger double tap and turns its speech off, the tutorial now tells you to do it once more, then start the engine with a one-finger double tap. Thanks for reporting it!",
            "CB and dispatcher volume: the radio voices have their own volume slider in Settings, right under Radio voices. Thanks for the idea!",
            "More keyboard keys: equals and minus for 10 faster or slower, Space for cruise control, K to skip docking, and slash to hear every key. In the menus, Command F starts Free Drive, Command P a Practice Drive and Command R continues a saved drive. Thanks for the idea!",
        ]),
        Version(number: "1.4.2", title: "Apple Music Fix", items: [
            "With Apple Music as your radio, the engine, road and other truck sounds now keep playing under your songs. Before, starting an Apple Music song cut them out, and they didn't come back when you turned the radio off. Thanks for reporting it!",
            "If a phone call or Siri stops the game's sound, it now comes back by itself afterwards.",
        ]),
        Version(number: "1.4.1", title: "Cruise Control", items: [
            "Cruise control for joystick driving: once you're at the speed you want, tap once with one finger, even while another finger steers. The truck holds that speed, so you can steer without it speeding up or slowing down. Slide up firmly to go faster for a moment; tap again, or slide down firmly to brake, to turn it off. On a keyboard, press C. Thanks for the idea!",
            "Holding a speed makes it much easier to slow down for weigh stations and toll booths: brake to the speed you need, then tap to hold it.",
            "Send Feedback now goes straight to the developer: no website and no account needed. Add your email if you'd like an answer.",
        ]),
        Version(number: "1.4", title: "Race Your Friends", items: [
            "Online Race: race a friend over the internet. One of you creates a race and gets a four-number room code, the other joins with it, and you both drive the same route at the same time. The game tells you who's ahead, and when the other truck is near you can hear it, pass it, or bump into it. Fastest time wins. Needs Game Center.",
            "Practice races against Robo Rick, at easy, normal or hard, with no internet needed.",
            "Real voices on the radio: the dispatcher, the Big Rig Radio DJ, and Big Mike and Smooth Rider on the CB now speak with recorded voices. Turn them off in Settings if you prefer.",
            "Silver Lake: a sixth town, up in the mountains, by Highway 21 from Cedar Falls or Ridge Road from Ridgeport. It ships spring water and maple syrup, and you can hear the river.",
            "The Road Train: two trailers, double the cargo and 60 percent more pay, but heavy, long and slow to stop. And the Silver Arrow, a sleek highway truck that sips fuel.",
            "Manual gearbox: shift yourself with three-finger swipes right and left (X and Z on a keyboard, stick clicks on a controller). Songs move to four-finger swipes. Settings, Manual gearbox.",
            "Rest stops: on long drives you get tired, and later start to drift. Stop at a truck stop for a quick nap and a well-rested bonus on your next delivery. Settings, Tiredness and naps.",
            "Advanced Tutorial on the main menu: a guided drive for the newer features, including truck stops and the engine brake on a steep hill.",
        ]),
        Version(number: "1.3", title: "Weekly Update", items: [
            "Duel Mode: two to four players on one phone, no internet needed. Pick a start, a cargo and a destination, then pass the phone. Everyone drives the same route with the same traffic and weather. Fastest time wins, and each crash adds 15 seconds. Thanks to Angela for the idea!",
            "Weekly Challenges: a new challenge every Monday, the same for every player, with a money prize. Find it at the top of the Job Board, and climb the new Weekly Challenges Won leaderboard.",
            "Tow truck jobs: buy the Tow Truck in the Garage and the Job Board fills with tow calls. Drive out to the stranded car, follow the beeps, stop right next to it to hook it up, and tow it to the mechanic or the owner's home. Crashes damage the customer's car.",
            "Your own music on the truck radio: pick songs from Apple Music, or add your own music files (MP3, M4A, WAV) from the Files app. Settings, Truck radio.",
            "Holiday events, all by themselves: pumpkins for Halloween, turkeys and pies for Thanksgiving, presents and Christmas trees (with a good chance of snow) for Christmas, and fireworks for New Year. Holiday loads pay a 15 percent bonus.",
            "A rival company: Speedy Freight is racing you for money every week. The Job Board tells you who's ahead, and the week's winner is announced the next Monday.",
            "Daily streak: your first delivery each day pays a bonus, bigger for every day in a row, up to $700.",
            "Career Stats: a new page on the main menu with your deliveries, money, distance, best streak, top Turbo speed and more.",
            "What's around me: swipe down with three fingers while driving (E on a keyboard, D-pad down on a controller) to hear the traffic near you, deer, the hill you're on, the next weigh station and the weather.",
            "Send Feedback: a new button on the main menu. Tell us about a bug or an idea, and your game version is filled in for you.",
        ]),
        Version(number: "1.2", title: "The Big Road Update", items: [
            "Save and Continue Later: pause a long drive and pick it up from the main menu, right where you left off.",
            "Drivers grow: after 20 deliveries they ask for a raise to move up a star. Pay it and they're faster and earn more. Ignore them for too long and they quit.",
            "A welcome setup the first time you play, to pick the settings that suit you. Run it again any time from Settings.",
            "Menus are upright now; driving stays sideways. Prefer sideways menus? Settings, Screen.",
            "A warning before each junction when your turn signal doesn't match the GPS route, so you don't miss your turn.",
            "Vibration comes back after you leave the game and return.",
            "VoiceOver stays on the driving screen during a drive.",
            "This What's New page.",
            "Fix: stopping at a truck stop without signaling now tells you to signal right, and signaling right while stopped there pulls you in, even a little past it. Thanks to Yara for reporting it!",
            "Day and night, from your phone's clock: crickets and quiet roads at night, birds at dawn.",
            "Deer on country and mountain roads, more of them at night. You hear them ahead: honk to scare them off, or slow right down. Turn them off in Settings.",
            "Construction zones: machines, backup beepers and a 25 mph (40 km/h) limit.",
            "Toll booths on Interstate 40: slow down to pay $5, or blow through and get a $75 fine.",
            "Every town sounds different: seagulls in Ridgeport, the steel mill in Ironton, the farm in Bayview, the sawmill in Cedar Falls.",
            "The Horn Shop in the Garage: train, ship, musical and twin trumpet horns. Try each one before you buy.",
            "Name your trucks and your company. Your truck's name is called out when you start a drive.",
            "Turbo Mode, a switch on the main menu: no speed limit, toward 200 mph, with your speed called out every 25 mph. Earn a bonus for your top speed on top of the normal pay. No police, but it burns fuel fast and crashes cut the bonus. Thanks to Reece for the idea!",
            "Weigh stations on the longer country roads: signal right and slow down to pull in, or get a $200 fine.",
            "Special cargo: livestock you can hear in the trailer (brake gently or they get scared), refrigerated loads with a humming cooling unit that spoil if you're late, oversize loads you must keep under 45 mph, and hazmat: the best pay, but one crash spills the load.",
            "Reputation, from Rookie to Legend: deliver on time, without crashes and stop on the mark to climb. Higher reputation pays more and unlocks oversize loads, hazmat and contracts.",
            "Company contracts: a client wants several loads delivered on time, for a big bonus at the end. Be late once and the contract is broken.",
            "Back into the loading dock by ear after each delivery: the beeps speed up as you get close, the backup alarm sounds, and the lane beep tells you if the trailer is crooked. A perfect dock pays a bonus. Skip it from the pause menu, or turn it off in Settings.",
            "Voices on the radio: a dispatcher who calls in at the start of jobs and warns you about storms, other truckers chatting on the CB, and a DJ with a weather report between songs on Big Rig Radio. Everything they say shows as captions.",
            "Five story missions, from The Medicine Run to The Legend's Load: each waits in its own town, opens with your reputation, and pays a big bonus when it's on time.",
            "Calls from your drivers: when a truck breaks down, send a tow or let them wait it out.",
            "Real hills: the engine strains on the climbs and gravity pulls you down the descents. Steep grades are called out ahead, the engine brake rumbles on the way down, and brakes ridden too hard get hot and fade. Runaway truck ramps on the mountain highway can save you.",
            "Snow and ice in winter, by your phone's calendar: the most slippery roads in the game, and deliveries pay 30 percent extra. Buy snow chains in the Garage for much better grip.",
            "Tire blowouts: a bang, and the truck pulls hard to one side. Hold your lane, slow down gently and stop for a roadside tire change.",
            "Truck wear: miles and crashes wear your trucks down. Worn trucks lose power and blow tires more often. Service them in the Garage.",
            "Depots: buy one in another town for half-price fuel there and 10 percent more pay on jobs leaving it.",
            "Bank loans: borrow up to $30,000 to grow faster, paid back a little from every delivery.",
            "Detours: now and then a road is closed for repairs. The job says so, your GPS goes around it, and the pay and time limit include the extra miles.",
            "Three new achievements: Oh Deer, Make Some Noise and Speed Demon. And a new Top Speed leaderboard.",
        ]),
        Version(number: "1.1", title: "Big Update", items: [
            "Eight new trucks: 11 in all, each with its own recorded engine sound and its own feel, including the electric Volt and the V12 Titan.",
            "Weather: rain and storms you hear on the cab, with wipers and thunder. Wet roads are slippery, and deliveries pay extra.",
            "23 achievements and Game Center leaderboards.",
            "Captions, driving buttons for Voice Control and Switch Control, Larger Text, Increase Contrast and Reduce Motion.",
            "iPad support.",
            "Steadier steering: the truck eases back to the middle of your lane when you're not steering.",
        ]),
        Version(number: "1.0", title: "First release on the App Store", items: [
            "Everything from the test builds below, approved by Apple and free for everyone.",
            "Drive a truck by sound: engine, lane beeps, rumble strips and curves called out ahead.",
            "A guided tutorial and a practice road.",
            "Jobs between towns with turn-by-turn GPS, money, three trucks, upgrades, fuel and truck stops.",
            "Police, traffic, hired drivers and a truck radio.",
        ]),
    ]

    /// The test builds before the App Store, oldest last. The whole game went from nothing to the App Store in a
    /// day, November 7, 2026, tested build by build on TestFlight.
    static let earlyBuilds: [Version] = [
        Version(number: "23", title: "The tutorial", items: [
            "A guided first drive that teaches every control, one step at a time.",
            "Traffic off by default; turn it on in Settings.",
            "This build became version 1.0.",
        ]),
        Version(number: "21", title: "Traffic", items: [
            "Oncoming cars, slower vehicles ahead to pass, and a passing lane on the interstate, all in 3D sound.",
        ]),
        Version(number: "20", title: "The drop-off beacon", items: [
            "Beeps like a parking sensor in the last 150 meters, so you can stop right on the drop-off.",
            "The fuel check before a job uses real measured fuel use.",
        ]),
        Version(number: "19", title: "Fairer money", items: [
            "Fuel, tows and crash costs rebalanced, after a job that should have paid $2,000 paid about $300.",
            "A warning before a job if you don't have enough fuel.",
        ]),
        Version(number: "18", title: "Hired drivers", items: [
            "Hire drivers who deliver in your trucks and earn money, even while the game is closed.",
        ]),
        Version(number: "17", title: "Air horn and police", items: [
            "A real air horn for every truck.",
            "Police cars that give you a ticket for speeding, but only when one is nearby.",
        ]),
        Version(number: "16", title: "The map", items: [
            "Towns, highways and turn-by-turn GPS: signal left or right at each junction.",
        ]),
        Version(number: "15", title: "Menu music fix", items: [
            "The menu music comes back after a drive.",
        ]),
        Version(number: "14", title: "Fuel and truck stops", items: [
            "Fuel runs down as you drive. Signal right to pull into a truck stop and fill up, or get towed.",
        ]),
        Version(number: "13", title: "Upgrades", items: [
            "Upgrade the engine, brakes, tires and fuel tank.",
        ]),
        Version(number: "12", title: "The garage", items: [
            "Three trucks to buy, each with its own engine sound: Old Reliable, the Workhorse and the Road King.",
        ]),
        Version(number: "11", title: "Tilt fix", items: [
            "Tilt steering works however you hold the phone, even flat.",
        ]),
        Version(number: "10", title: "Easier steering", items: [
            "Steering help: the truck moves sideways when you steer and stops drifting when you let go. Made after a first delivery with 111 crashes.",
        ]),
        Version(number: "9", title: "Money and jobs", items: [
            "Money in the bank, delivery jobs with pay and bonuses, and pay for Free Drive.",
        ]),
        Version(number: "8", title: "A real engine", items: [
            "Recorded engine sounds for Old Reliable, and new upbeat music.",
        ]),
        Version(number: "7", title: "Music", items: [
            "Menu music and a radio in the truck.",
        ]),
        Version(number: "6", title: "Drives that end", items: [
            "The practice drive ends at a drop-off, and the pause menu shows how your trip is going.",
        ]),
        Version(number: "5", title: "The very first drive", items: [
            "One truck on a practice road full of curves.",
            "Start the engine, accelerate, brake and steer by tilting the phone or with a one-finger joystick.",
            "Lane beeps in the ear you're drifting toward, rumble strips, curves called out ahead, and a spoken dashboard.",
        ]),
    ]

    static let comingSoon: [String] = [
        "New trucks and double trailers, and a sixth town on a bigger map.",
        "Rest stops, a manual gearbox option, and a \"What's around me\" gesture.",
        "Recorded voices for the dispatcher, the CB truckers and the radio DJ.",
        "Have an idea for trucking? Tell us: player ideas, like Turbo Mode, go straight into the game.",
    ]

    static var current: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? versions[0].number }
}

struct WhatsNewView: View {
    /// Shown by itself after an update: has a "Let's Drive" button to close it.
    var onDone: (() -> Void)?
    @AccessibilityFocusState private var titleFocused: Bool

    var body: some View {
        List {
            // 1.5: Let's Drive at the top too, so you don't have to swipe past every version to close it.
            if let onDone {
                Section {
                    Button("Let's Drive", action: onDone).font(.title3.bold())
                        .svButton("Let's Drive", hint: "Closes What's New.", action: onDone)
                }
            }
            ForEach(Changelog.versions) { version in
                Section {
                    ForEach(version.items, id: \.self) { Text($0).svText($0) }
                } header: {
                    if version.number == Changelog.versions[0].number {
                        Text(version.heading)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityFocused($titleFocused)
                            .svHeader(version.heading)
                    } else {
                        Text(version.heading).accessibilityAddTraits(.isHeader).svHeader(version.heading)
                    }
                }
            }
            Section {
                ForEach(Changelog.comingSoon, id: \.self) { Text($0).svText($0) }
            } header: {
                Text("Coming soon").accessibilityAddTraits(.isHeader).svHeader("Coming soon")
            } footer: {
                Text("Have an idea or found a problem? We'd love to hear it. This is a trucking game, so the ideas that make it in are about trucks, roads, jobs and towns.")
                    .svText("Have an idea or found a problem? We'd love to hear it. This is a trucking game, so the ideas that make it in are about trucks, roads, jobs and towns.")
            }
            Section {
                Text("Accessible Truck Simulator went from nothing to the App Store in one day, November 7, 2026, tested build by build. Here's how it grew, newest first.")
                    .svText("Accessible Truck Simulator went from nothing to the App Store in one day, November 7, 2026, tested build by build. Here's how it grew, newest first.")
            } header: {
                Text("Before the App Store").accessibilityAddTraits(.isHeader).svHeader("Before the App Store")
            }
            ForEach(Changelog.earlyBuilds) { build in
                Section {
                    ForEach(build.items, id: \.self) { Text($0).svText($0) }
                } header: {
                    Text(build.heading).accessibilityAddTraits(.isHeader).svHeader(build.heading)
                }
            }
            if let onDone {
                Section {
                    Button("Let's Drive", action: onDone).font(.title3.bold())
                        .svButton("Let's Drive", hint: "Closes What's New.", action: onDone)
                }
            }
        }
        .navigationTitle("What's New")
        .svScreen("What's New")
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { titleFocused = true } }
    }
}
