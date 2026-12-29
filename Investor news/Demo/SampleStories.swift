import Foundation

nonisolated struct SampleText: Sendable {
    let en: String
    let da: String

    init(_ en: String, _ da: String) {
        self.en = en
        self.da = da
    }

    func callAsFunction(_ isDanish: Bool) -> String {
        isDanish ? da : en
    }
}

nonisolated struct SampleStory: Sendable {
    let id: String
    let topic: NewsTopic
    let image: String
    let titles: [SampleText]
    let body: [SampleText]

    static func named(_ id: String) -> SampleStory? {
        (companies + themes).first { $0.id == id }
    }

    static let companies = [
        SampleStory(
            id: "tindvik-service",
            topic: .energy,
            image: "news-2",
            titles: [
                SampleText("Tindvik Energi wins service contract for 48 offshore turbines", "Tindvik Energi vinder serviceaftale på 48 havvindmøller"),
                SampleText("Service contract for 48 offshore turbines goes to Tindvik Energi", "Serviceaftale på 48 havvindmøller går til Tindvik Energi"),
                SampleText("Tindvik Energi to service 48 offshore turbines for ten years", "Tindvik Energi skal servicere 48 havvindmøller i ti år"),
            ],
            body: [
                SampleText("Tindvik Energi will look after the drive and control systems in 48 offshore turbines for the next ten years. The contract covers planned visits, spare parts and remote monitoring from the company's control room.", "Tindvik Energi skal passe driv- og styresystemer i 48 havvindmøller de næste ti år. Aftalen dækker planlagte besøg, reservedele og overvågning fra selskabets kontrolrum."),
                SampleText("Service is a third of the company's revenue. The contracts run for many years, so the income is easier to predict than the sale of new systems.", "Service er en tredjedel af selskabets omsætning. Aftalerne løber i mange år, så indtægten er lettere at forudse end salget af nye systemer."),
            ]
        ),
        SampleStory(
            id: "solvkaer-route",
            topic: .shipping,
            image: "news-1",
            titles: [
                SampleText("Sølvkær Lines opens weekly route between Aarhus and Klaipeda", "Sølvkær Lines åbner ugentlig rute mellem Aarhus og Klaipeda"),
                SampleText("New weekly route: Sølvkær Lines links Aarhus with Klaipeda", "Ny ugentlig rute: Sølvkær Lines forbinder Aarhus med Klaipeda"),
                SampleText("Sølvkær Lines adds Klaipeda to its weekly routes from Aarhus", "Sølvkær Lines føjer Klaipeda til sine ugentlige ruter fra Aarhus"),
            ],
            body: [
                SampleText("Sølvkær Lines will sail containers between Aarhus and Klaipeda once a week. One ship serves the route from the start, and a second can join if the bookings hold.", "Sølvkær Lines sejler fremover containere mellem Aarhus og Klaipeda en gang om ugen. Et skib betjener ruten fra start, og et mere kan komme til, hvis bookingerne holder."),
                SampleText("The company runs short sea routes between Nordic and Baltic ports. Its customers are mostly makers of furniture, food and building materials.", "Selskabet sejler korte ruter mellem havne i Norden og Baltikum. Kunderne er især producenter af møbler, fødevarer og byggematerialer."),
            ]
        ),
        SampleStory(
            id: "brantholm-test",
            topic: .health,
            image: "news-3",
            titles: [
                SampleText("Brantholm Biosciences launches faster protein test for labs", "Brantholm Biosciences lancerer hurtigere proteintest til laboratorier"),
                SampleText("Labs get faster protein test from Brantholm Biosciences", "Laboratorier får hurtigere proteintest fra Brantholm Biosciences"),
                SampleText("Faster protein test: Brantholm Biosciences updates its instrument", "Hurtigere proteintest: Brantholm Biosciences opdaterer sit instrument"),
            ],
            body: [
                SampleText("Brantholm Biosciences has launched a protein test that gives an answer in 40 minutes. The previous version took just over two hours.", "Brantholm Biosciences har lanceret en proteintest, der giver svar på 40 minutter. Den tidligere udgave tog godt to timer."),
                SampleText("The test runs on the instrument that many customers already have. The company earns most of its money on the reagents that every test uses up.", "Testen kører på det instrument, som mange kunder allerede har. Selskabet tjener de fleste penge på de reagenser, som hver test bruger."),
            ]
        ),
        SampleStory(
            id: "tindvik-backlog",
            topic: .energy,
            image: "news-8",
            titles: [
                SampleText("Tindvik Energi has orders for DKK 2,340 million on its books", "Tindvik Energi har ordrer for 2.340 mio. kr. i bøgerne"),
                SampleText("Order books at Tindvik Energi stand at DKK 2,340 million", "Ordrebøgerne hos Tindvik Energi står på 2.340 mio. kr."),
            ],
            body: [
                SampleText("Tindvik Energi has an order backlog of DKK 2,340 million, 16 per cent more than a year earlier. That is more than a full year of revenue.", "Tindvik Energi har en ordrebeholdning på 2.340 mio. kr., 16 pct. mere end et år tidligere. Det svarer til mere end et års omsætning."),
                SampleText("In the third quarter the company took in more orders than it delivered: 1.16 kroner for every krone of revenue.", "I tredje kvartal fik selskabet flere ordrer ind, end det leverede: 1,16 krone for hver krone omsætning."),
            ]
        ),
        SampleStory(
            id: "solvkaer-ships",
            topic: .shipping,
            image: "news-5",
            titles: [
                SampleText("Sølvkær Lines orders two container ships ready for methanol", "Sølvkær Lines bestiller to containerskibe, der er klar til metanol"),
                SampleText("Two methanol ships on order at Sølvkær Lines", "To metanolskibe i ordre hos Sølvkær Lines"),
                SampleText("Sølvkær Lines renews its fleet with two methanol ships", "Sølvkær Lines fornyer flåden med to skibe til metanol"),
            ],
            body: [
                SampleText("Sølvkær Lines has ordered two container ships that can run on methanol. They replace two of the oldest ships in the fleet.", "Sølvkær Lines har bestilt to containerskibe, der kan sejle på metanol. De afløser to af de ældste skibe i flåden."),
                SampleText("The ships are small enough for the short routes between Nordic and Baltic ports, and carry about a tenth more containers than the ones they replace.", "Skibene er små nok til de korte ruter mellem havne i Norden og Baltikum og kan tage omkring en tiendedel flere containere end dem, de afløser."),
            ]
        ),
        SampleStory(
            id: "brantholm-plant",
            topic: .health,
            image: "news-8",
            titles: [
                SampleText("Brantholm Biosciences doubles the size of its reagent plant", "Brantholm Biosciences fordobler sin reagensfabrik"),
                SampleText("Reagent plant at Brantholm Biosciences to double in size", "Reagensfabrikken hos Brantholm Biosciences bliver dobbelt så stor"),
            ],
            body: [
                SampleText("Brantholm Biosciences is adding a second hall to the plant that makes its reagents. The plant has been close to full capacity.", "Brantholm Biosciences bygger en hal mere til den fabrik, der fremstiller selskabets reagenser. Fabrikken har været tæt på fuld kapacitet."),
                SampleText("The building is paid for from the company's own cash. Management expects the first products from the new hall in the second half of the year.", "Byggeriet betales af selskabets egen kasse. Ledelsen venter de første produkter fra den nye hal i andet halvår."),
            ]
        ),
        SampleStory(
            id: "tindvik-digital",
            topic: .tech,
            image: "news-10",
            titles: [
                SampleText("Monitoring software is the fastest growing part of Tindvik Energi", "Overvågningssoftware er den del af Tindvik Energi, der vokser hurtigst"),
                SampleText("Tindvik Energi grows fastest in monitoring software", "Tindvik Energi vokser hurtigst i overvågningssoftware"),
                SampleText("Monitoring software grows to a tenth of revenue at Tindvik Energi", "Overvågningssoftware står for en tiendedel af omsætningen hos Tindvik Energi"),
            ],
            body: [
                SampleText("The digital business at Tindvik Energi had revenue of DKK 53 million in the third quarter, 39 per cent more than a year before.", "Den digitale forretning i Tindvik Energi omsatte for 53 mio. kr. i tredje kvartal, 39 pct. mere end året før."),
                SampleText("The software reads sensors in the turbine and warns before a part wears out. Customers pay by subscription.", "Softwaren læser sensorer i møllen og advarer, før en del bliver slidt op. Kunderne betaler i abonnement."),
            ]
        ),
        SampleStory(
            id: "solvkaer-capacity",
            topic: .shipping,
            image: "news-1",
            titles: [
                SampleText("Sølvkær Lines sails with 91 per cent of its containers full", "Sølvkær Lines sejler med 91 pct. af containerne fyldt"),
                SampleText("Ships at Sølvkær Lines are 91 per cent full", "Skibene hos Sølvkær Lines er 91 pct. fyldt"),
            ],
            body: [
                SampleText("Sølvkær Lines used 91 per cent of the space on its ships in the latest quarter. A year ago the figure was 86 per cent.", "Sølvkær Lines brugte 91 pct. af pladsen på sine skibe i det seneste kvartal. For et år siden var tallet 86 pct."),
                SampleText("Full ships matter more than high rates on short routes, because fuel and port calls cost nearly the same with half a load.", "Fyldte skibe betyder mere end høje rater på korte ruter, fordi brændstof og havneanløb koster næsten det samme med halv last."),
            ]
        ),
        SampleStory(
            id: "brantholm-research",
            topic: .health,
            image: "news-3",
            titles: [
                SampleText("Brantholm Biosciences signs research agreement with five universities", "Brantholm Biosciences indgår forskningsaftale med fem universiteter"),
                SampleText("Five universities to test instruments from Brantholm Biosciences", "Fem universiteter skal teste instrumenter fra Brantholm Biosciences"),
            ],
            body: [
                SampleText("Five universities will test the next instrument from Brantholm Biosciences before it goes on sale. They get early access, and the company gets data from daily use.", "Fem universiteter skal teste det næste instrument fra Brantholm Biosciences, før det kommer i handel. De får tidlig adgang, og selskabet får data fra hverdagen."),
                SampleText("The agreement runs for three years and has no fixed value.", "Aftalen løber i tre år og har ikke en fast værdi."),
            ]
        ),
        SampleStory(
            id: "tindvik-hall",
            topic: .energy,
            image: "news-9",
            titles: [
                SampleText("Tindvik Energi looks for 60 engineers for new test hall", "Tindvik Energi søger 60 ingeniører til ny testhal"),
                SampleText("New test hall: Tindvik Energi hires 60 engineers", "Ny testhal: Tindvik Energi ansætter 60 ingeniører"),
                SampleText("Tindvik Energi builds test hall for larger turbines", "Tindvik Energi bygger testhal til større møller"),
            ],
            body: [
                SampleText("Tindvik Energi is building a hall where it can test control systems for the largest offshore turbines. The company wants to hire 60 engineers for it.", "Tindvik Energi bygger en hal, hvor selskabet kan teste styresystemer til de største havvindmøller. Selskabet vil ansætte 60 ingeniører til den."),
                SampleText("Testing on land is cheaper than finding a fault at sea, where a single visit can cost more than the part that is replaced.", "Det er billigere at teste på land end at finde en fejl til havs, hvor et enkelt besøg kan koste mere end den del, der skiftes."),
            ]
        ),
        SampleStory(
            id: "solvkaer-power",
            topic: .energy,
            image: "news-9",
            titles: [
                SampleText("Sølvkær Lines connects its ships to power from land", "Sølvkær Lines kobler skibene til strøm fra land"),
                SampleText("Power from land for ships at Sølvkær Lines", "Strøm fra land til skibene hos Sølvkær Lines"),
            ],
            body: [
                SampleText("Ships from Sølvkær Lines can now switch off their engines while they load in three ports. They take electricity from the quay instead.", "Skibe fra Sølvkær Lines kan nu slukke motorerne, mens de laster i tre havne. De får i stedet strøm fra kajen."),
                SampleText("It saves fuel and makes the harbour quieter. The ports pay for the plant on land, the shipping company for the equipment on board.", "Det sparer brændstof og gør havnen mere stille. Havnene betaler for anlægget på land, rederiet for udstyret om bord."),
            ]
        ),
        SampleStory(
            id: "brantholm-outlook",
            topic: .business,
            image: "news-4",
            titles: [
                SampleText("Brantholm Biosciences keeps its outlook for the year", "Brantholm Biosciences fastholder forventningerne til året"),
                SampleText("Unchanged outlook for the year at Brantholm Biosciences", "Uændrede forventninger til året hos Brantholm Biosciences"),
                SampleText("Brantholm Biosciences repeats its outlook for the year", "Brantholm Biosciences gentager forventningerne til året"),
            ],
            body: [
                SampleText("Brantholm Biosciences still expects revenue to grow by 9 to 12 per cent this year. The latest quarter was in the middle of that range.", "Brantholm Biosciences venter stadig, at omsætningen vokser 9 til 12 pct. i år. Det seneste kvartal lå midt i intervallet."),
                SampleText("Instruments sell unevenly from quarter to quarter. Reagents grow more steadily and make up most of the profit.", "Salget af instrumenter svinger fra kvartal til kvartal. Reagenser vokser mere jævnt og står for det meste af overskuddet."),
            ]
        ),
        SampleStory(
            id: "tindvik-outlook",
            topic: .energy,
            image: "news-2",
            titles: [
                SampleText("Tindvik Energi guidance points to revenue above DKK 2 billion", "Tindvik Energi venter en omsætning på over 2 mia. kr."),
                SampleText("Revenue above DKK 2 billion in sight at Tindvik Energi", "Omsætning på over 2 mia. kr. i sigte hos Tindvik Energi"),
            ],
            body: [
                SampleText("Tindvik Energi expects revenue of DKK 2,020 to 2,080 million in 2026 and an EBITDA margin of 15.5 to 16.5 per cent.", "Tindvik Energi venter en omsætning på 2.020 til 2.080 mio. kr. i 2026 og en EBITDA-margin på 15,5 til 16,5 pct."),
                SampleText("The first nine months brought in DKK 1,503 million, 18 per cent more than the year before.", "De første ni måneder gav 1.503 mio. kr., 18 pct. mere end året før."),
            ]
        ),
        SampleStory(
            id: "solvkaer-dividend",
            topic: .shipping,
            image: "news-5",
            titles: [
                SampleText("Sølvkær Lines wants to pay 40 per cent of profit as dividend", "Sølvkær Lines vil betale 40 pct. af overskuddet i udbytte"),
                SampleText("Dividend of 40 per cent of profit is the goal at Sølvkær Lines", "Udbytte på 40 pct. af overskuddet er målet hos Sølvkær Lines"),
            ],
            body: [
                SampleText("Sølvkær Lines has set a goal to pay out 40 per cent of its profit as dividend each year. Until now the board has decided the amount from year to year.", "Sølvkær Lines har sat som mål at betale 40 pct. af overskuddet ud som udbytte hvert år. Hidtil har bestyrelsen besluttet beløbet fra år til år."),
                SampleText("The rest goes to new ships and to paying off debt.", "Resten går til nye skibe og til at betale gæld af."),
            ]
        ),
    ]

    static let themes = [
        SampleStory(
            id: "mortgage",
            topic: .banking,
            image: "news-7",
            titles: [
                SampleText("How a rate cut reaches your mortgage", "Sådan når en rentenedsættelse frem til dit boliglån"),
                SampleText("From central bank to mortgage: how a rate cut travels", "Fra centralbank til boliglån: sådan rejser en rentenedsættelse"),
            ],
            body: [
                SampleText("A central bank sets the price of money for one night. Banks and mortgage lenders pass it on, first to loans with a variable rate.", "En centralbank bestemmer prisen på penge i ét døgn. Banker og realkreditinstitutter sender den videre, først til lån med variabel rente."),
                SampleText("Loans with a fixed rate follow long bond yields, which often move before the decision, because investors have already guessed it.", "Lån med fast rente følger de lange obligationsrenter, som ofte flytter sig før beslutningen, fordi investorerne allerede har gættet den."),
            ]
        ),
        SampleStory(
            id: "report",
            topic: .economy,
            image: "news-4",
            titles: [
                SampleText("Five things to look for in an interim report", "Fem ting at kigge efter i en delårsrapport"),
                SampleText("Interim report in hand? Look for these five things", "Delårsrapport i hånden? Kig efter disse fem ting"),
            ],
            body: [
                SampleText("Start with organic growth, the margin, cash flow, the order book and the outlook. The outlook usually moves the share more than the quarter does.", "Begynd med den organiske vækst, marginen, pengestrømmen, ordrebogen og forventningerne. Forventningerne flytter som regel aktien mere end kvartalet."),
                SampleText("Then compare with what analysts expected. A good number can be a disappointment if the market had hoped for a better one.", "Sammenlign så med det, analytikerne ventede. Et godt tal kan være en skuffelse, hvis markedet havde håbet på et bedre."),
            ]
        ),
        SampleStory(
            id: "buyback",
            topic: .business,
            image: "news-4",
            titles: [
                SampleText("What a share buyback does to earnings per share", "Det gør et aktietilbagekøb ved indtjeningen pr. aktie"),
                SampleText("Share buyback explained: fewer shares, more earnings on each", "Aktietilbagekøb forklaret: færre aktier, mere indtjening på hver"),
            ],
            body: [
                SampleText("When a company buys its own shares and cancels them, the same profit is spread over fewer shares. Earnings per share go up even if the business does not grow.", "Når et selskab køber sine egne aktier og annullerer dem, bliver det samme overskud fordelt på færre aktier. Indtjeningen pr. aktie stiger, også hvis forretningen ikke vokser."),
                SampleText("It is still money out of the company. A buyback at a high price can be worse for owners than a dividend.", "Det er stadig penge ud af selskabet. Et tilbagekøb til en høj kurs kan være dårligere for ejerne end et udbytte."),
            ]
        ),
        SampleStory(
            id: "grid",
            topic: .energy,
            image: "news-9",
            titles: [
                SampleText("Why the power grid decides how fast wind can grow", "Derfor afgør elnettet, hvor hurtigt vindkraft kan vokse"),
                SampleText("Wind power waits for the grid", "Vindkraften venter på elnettet"),
            ],
            body: [
                SampleText("A wind farm can be built in a couple of years. The cables and substations that carry its power often take longer, because they cross many properties and need many permits.", "En vindmøllepark kan bygges på et par år. Kablerne og transformerstationerne, der skal føre strømmen væk, tager ofte længere tid, fordi de krydser mange ejendomme og kræver mange tilladelser."),
                SampleText("Until the grid is ready, turbines may have to stop on windy days, and that costs the owner income.", "Indtil nettet er klar, kan møllerne være nødt til at stå stille på dage med meget vind, og det koster ejeren indtægter."),
            ]
        ),
        SampleStory(
            id: "freight",
            topic: .shipping,
            image: "news-5",
            titles: [
                SampleText("Container freight rates explained in four minutes", "Fragtrater på containere forklaret på fire minutter"),
                SampleText("What sets the freight rate for a container", "Det bestemmer fragtraten på en container"),
            ],
            body: [
                SampleText("The rate depends on how many ships there are for the goods that need moving. New ships take years to build, so rates can swing a lot before supply catches up.", "Raten afhænger af, hvor mange skibe der er til de varer, der skal flyttes. Nye skibe tager år at bygge, så raterne kan svinge meget, før udbuddet følger med."),
                SampleText("Longer detours also use up ships. When a passage closes, the fleet becomes smaller in practice without a single ship being scrapped.", "Længere omveje bruger også skibe. Når en passage lukker, bliver flåden mindre i praksis, uden at et eneste skib bliver skrottet."),
            ]
        ),
        SampleStory(
            id: "krone",
            topic: .economy,
            image: "news-7",
            titles: [
                SampleText("How the krone stays close to the euro", "Sådan holder kronen sig tæt på euroen"),
                SampleText("The krone and the euro: a fixed rate in daily work", "Kronen og euroen: en fast kurs i hverdagen"),
            ],
            body: [
                SampleText("Denmark holds the krone close to a fixed rate against the euro. If it moves too far, Danmarks Nationalbank buys or sells kroner, or changes its interest rate.", "Danmark holder kronen tæt på en fast kurs over for euroen. Hvis den flytter sig for langt, køber eller sælger Nationalbanken kroner eller ændrer sin rente."),
                SampleText("That is why Danish interest rates follow the euro area closely, also when the Danish economy moves in another direction.", "Derfor følger danske renter euroområdet tæt, også når dansk økonomi bevæger sig i en anden retning."),
            ]
        ),
        SampleStory(
            id: "datacentres",
            topic: .tech,
            image: "news-10",
            titles: [
                SampleText("Data centres and their appetite for power", "Datacentre og deres appetit på strøm"),
                SampleText("Why data centres need so much power", "Derfor bruger datacentre så meget strøm"),
            ],
            body: [
                SampleText("A server turns almost all its power into heat. Cooling it takes more power, so the site needs a strong connection to the grid from the first day.", "En server laver næsten al sin strøm om til varme. Det kræver mere strøm at køle den, så stedet skal have en stærk forbindelse til elnettet fra første dag."),
                SampleText("Some centres sell the heat to homes nearby. It works best where there is already a district heating network.", "Nogle centre sælger varmen til boliger i nærheden. Det fungerer bedst, hvor der allerede er fjernvarme."),
            ]
        ),
        SampleStory(
            id: "bonds",
            topic: .economy,
            image: "news-7",
            titles: [
                SampleText("Why bond prices fall when yields rise", "Derfor falder obligationskurser, når renten stiger"),
                SampleText("Bond prices and yields: two ends of a seesaw", "Obligationskurser og renter: to ender af en vippe"),
            ],
            body: [
                SampleText("A bond pays a fixed amount. If new bonds pay more, the old one is worth less, and its price falls until the return is the same.", "En obligation betaler et fast beløb. Hvis nye obligationer betaler mere, er den gamle mindre værd, og kursen falder, indtil afkastet er det samme."),
                SampleText("The longer the bond runs, the more its price moves for the same change in yield.", "Jo længere obligationen løber, jo mere flytter kursen sig ved den samme ændring i renten."),
            ]
        ),
        SampleStory(
            id: "trials",
            topic: .health,
            image: "news-3",
            titles: [
                SampleText("The three phases of a drug trial, for investors", "De tre faser i et medicinforsøg, for investorer"),
                SampleText("Drug trial in three phases: what investors should know", "Medicinforsøg i tre faser: det bør investorer vide"),
            ],
            body: [
                SampleText("Phase one tests safety in a few people. Phase two looks for an effect. Phase three compares the drug with today's treatment in many patients.", "Fase et tester sikkerheden hos få personer. Fase to leder efter en effekt. Fase tre sammenligner medicinen med dagens behandling hos mange patienter."),
                SampleText("Most drugs never get through all three, so a small company with one product can lose most of its value on one result.", "De fleste lægemidler når aldrig gennem alle tre, så et lille selskab med ét produkt kan tabe det meste af sin værdi på ét resultat."),
            ]
        ),
        SampleStory(
            id: "rights",
            topic: .business,
            image: "news-6",
            titles: [
                SampleText("What a rights issue means if you already own the share", "Det betyder en fortegningsemission, hvis du allerede ejer aktien"),
                SampleText("Rights issue: buy, sell or do nothing", "Fortegningsemission: køb, sælg eller lad være"),
            ],
            body: [
                SampleText("In a rights issue the current owners may buy new shares first, usually at a discount. The right itself has a value and can often be sold.", "I en fortegningsemission må de nuværende ejere købe nye aktier først, som regel med rabat. Selve retten har en værdi og kan ofte sælges."),
                SampleText("Doing nothing is the expensive choice: the right can expire without value, and your part of the company gets smaller.", "Det dyre valg er at lade være: Retten kan udløbe uden værdi, og din del af selskabet bliver mindre."),
            ]
        ),
        SampleStory(
            id: "housing",
            topic: .realEstate,
            image: "news-6",
            titles: [
                SampleText("What moves the price of a flat in the big cities", "Det flytter prisen på en lejlighed i de store byer"),
                SampleText("Flat prices in the big cities follow rates and new homes", "Lejlighedspriser i de store byer følger renten og nye boliger"),
            ],
            body: [
                SampleText("Interest rates decide how much buyers can borrow. The number of new homes decides how many of them have to bid on the same flat.", "Renten afgør, hvor meget køberne kan låne. Antallet af nye boliger afgør, hvor mange af dem der skal byde på den samme lejlighed."),
                SampleText("Building starts fall when rates go up, and that is felt a few years later, when the homes are missing.", "Der bliver bygget mindre, når renten stiger, og det mærkes nogle år senere, når boligerne mangler."),
            ]
        ),
        SampleStory(
            id: "shorting",
            topic: .economy,
            image: "news-4",
            titles: [
                SampleText("What short interest tells you, and what it does not", "Det fortæller shortpositioner dig, og det gør de ikke"),
                SampleText("Short interest explained: a bet, not a forecast", "Shortpositioner forklaret: et væddemål, ikke en prognose"),
            ],
            body: [
                SampleText("A short seller borrows a share, sells it and hopes to buy it back cheaper. A high short interest shows that some investors expect a fall.", "En shortsælger låner en aktie, sælger den og håber at købe den billigere tilbage. En høj andel af shortpositioner viser, at nogle investorer venter et fald."),
                SampleText("It does not say that they are right, and some of them only cover the risk in another position.", "Det siger ikke, at de har ret, og nogle af dem dækker kun risikoen i en anden position."),
            ]
        ),
        SampleStory(
            id: "cashflow",
            topic: .business,
            image: "news-8",
            titles: [
                SampleText("Why cash flow can fall while profit rises", "Derfor kan pengestrømmen falde, mens overskuddet stiger"),
                SampleText("Cash flow or profit: which one to trust", "Pengestrøm eller overskud: hvad skal man stole på"),
            ],
            body: [
                SampleText("A sale counts as profit when it is delivered, not when it is paid. A company that grows fast can show a fine profit and still run out of cash.", "Et salg tæller som overskud, når det er leveret, ikke når det er betalt. Et selskab i hurtig vækst kan vise et flot overskud og alligevel mangle penge i kassen."),
                SampleText("Look at stock and unpaid invoices. If they grow faster than revenue for several quarters, ask why.", "Se på varelageret og de ubetalte regninger. Hvis de vokser hurtigere end omsætningen i flere kvartaler, så spørg hvorfor."),
            ]
        ),
        SampleStory(
            id: "dollar",
            topic: .world,
            image: "news-1",
            titles: [
                SampleText("How the dollar moves the figures of an exporter", "Sådan flytter dollaren tallene hos en eksportør"),
                SampleText("Exporters and the dollar: why the same sale is worth less", "Eksportører og dollaren: derfor er det samme salg mindre værd"),
            ],
            body: [
                SampleText("A company that sells in dollars and pays wages in kroner earns less when the dollar falls, even if it sells the same number of goods.", "Et selskab, der sælger i dollar og betaler løn i kroner, tjener mindre, når dollaren falder, også hvis det sælger lige så mange varer."),
                SampleText("Many hedge the next few quarters. That postpones the effect but does not remove it.", "Mange sikrer sig for de næste kvartaler. Det udskyder virkningen, men fjerner den ikke."),
            ]
        ),
    ]
}
