import Foundation

/// The names of the kinds of objects, for those without a name of their own.
enum KindNames {
    /// The labels of a Russian map, by `key=value`.
    static let russianLabels: [String: String] = {
        var out: [String: String] = [:]
        for raw in StyleAssets.russianLabels.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.hasPrefix("#"), let bar = line.firstIndex(of: "|") else { continue }
            out[String(line[..<bar])] = String(line[line.index(after: bar)...])
        }
        return out
    }()

    /// Kinds missing in both lists, and those with a plural in the hide list.
    private static let russianExtras: [String: String] = [
        "natural=tree": "Дерево",
        "mountain_pass=yes": "Перевал",
        "amenity=parking": "Парковка",
        "amenity=vending_machine": "Торговый автомат",
        "man_made=lighthouse": "Маяк",
        "man_made=survey_point": "Геодезический пункт",
        "man_made=beacon": "Навигационный знак",
        "office=government": "Госучреждение",
        "leisure=slipway": "Спуск для лодок"
    ]

    /// Kinds that the map leaves unnamed or names in English, for the .gpi alone: there a description
    /// that repeats them is dropped.
    private static let russianPlaces: [String: String] = [
        "man_made=boundary_stone": "Межевой знак",
        "man_made=surveillance": "Камера наблюдения",
        "man_made=water_tap": "Водопроводный кран",
        "man_made=cairn": "Каменный тур",
        "man_made=obelisk": "Обелиск",
        "man_made=satellite_dish": "Спутниковая антенна",
        "man_made=manhole": "Люк",
        "man_made=water_plant": "Станция водоподготовки",
        "man_made=observatory": "Обсерватория",
        "man_made=windmill": "Ветряная мельница",
        "man_made=watermill": "Водяная мельница",
        "man_made=adit": "Штольня",
        "natural=wood": "Лес",
        "natural=scrub": "Кустарник",
        "natural=heath": "Пустошь",
        "natural=grassland": "Луг",
        "natural=bare_rock": "Скалы",
        "natural=scree": "Осыпь",
        "natural=sand": "Песок",
        "natural=mud": "Грязь",
        "natural=saddle": "Седловина",
        "natural=sinkhole": "Карстовая воронка",
        "waterway=waterfall": "Водопад",
        "waterway=water_point": "Пункт набора воды для судов",
        "amenity=hospital": "Больница",
        "amenity=clinic": "Поликлиника",
        "amenity=doctors": "Врач",
        "amenity=dentist": "Стоматология",
        "amenity=restaurant": "Ресторан",
        "amenity=internet_cafe": "Интернет-кафе",
        "amenity=childcare": "Присмотр за детьми",
        "amenity=water_point": "Пункт набора воды",
        "amenity=parking_entrance": "Въезд на парковку",
        "amenity=waste_basket": "Урна",
        "amenity=bicycle_rental": "Прокат велосипедов",
        "amenity=bicycle_repair_station": "Велоремонтная стойка",
        "amenity=kick-scooter_rental": "Прокат самокатов",
        "amenity=boat_sharing": "Прокат лодок",
        "amenity=payment_terminal": "Платёжный терминал",
        "amenity=hunting_stand": "Охотничья вышка",
        "amenity=events_venue": "Зал для мероприятий",
        "amenity=binoculars": "Смотровой бинокль",
        "amenity=animal_shelter": "Приют для животных",
        "leisure=swimming_area": "Место для купания",
        "leisure=bathing_place": "Место для купания",
        "leisure=swimming_pool": "Бассейн",
        "leisure=fitness_station": "Уличные тренажёры",
        "leisure=fitness_centre": "Фитнес-центр",
        "leisure=sports_centre": "Спортивный центр",
        "leisure=sports_hall": "Спортивный зал",
        "leisure=picnic_table": "Стол для пикника",
        "leisure=resort": "База отдыха",
        "leisure=horse_riding": "Конный клуб",
        "leisure=bird_hide": "Укрытие для наблюдения за птицами",
        "leisure=bandstand": "Эстрада",
        "leisure=firepit": "Кострище",
        "leisure=sauna": "Сауна",
        "information=guidepost": "Указатель",
        "information=board": "Информационный щит",
        "information=map": "Щит с картой",
        "historic=boundary_stone": "Межевой знак",
        "historic=house": "Старинный дом",
        "historic=hotel": "Старинная гостиница",
        "historic=hospital": "Старинная больница",
        "historic=checkpoint": "Старая застава",
        "historic=wayside_cross": "Придорожный крест",
        "historic=milestone": "Верстовой столб",
        "historic=wreck": "Остов судна",
        "historic=mine": "Старый рудник",
        "historic=fort": "Форт",
        "office=company": "Компания",
        "office=insurance": "Страхование",
        "office=lawyer": "Юрист",
        "office=research": "Научное учреждение",
        "craft=shoemaker": "Ремонт обуви",
        "craft=photographer": "Фотограф",
        "craft=beekeeper": "Пасека",
        "craft=joiner": "Столярная мастерская",
        "craft=carpenter": "Плотницкая мастерская",
        "craft=upholsterer": "Перетяжка мебели",
        "craft=electronics_repair": "Ремонт электроники",
        "craft=yes": "Мастерская",
        "shop=leather": "Кожаные изделия",
        "shop=decoration": "Предметы интерьера",
        "shop=games": "Настольные игры",
        "place=house": "Дом",
        "place=locality": "Урочище",
        "place=neighbourhood": "Квартал",
        "place=quarter": "Микрорайон",
        "place=islet": "Островок",
        "place=island": "Остров",
        "place=plot": "Участок",
        "place=allotments": "Садоводство",
        "place=isolated_dwelling": "Хутор",
        "place=farm": "Ферма",
        "place=square": "Площадь",
        "place=hamlet": "Деревня",
        "place=village": "Село",
        "aerialway=station": "Станция канатной дороги"
    ]

    static func name(key: String, value: String, language: String) -> String {
        // `yes` is no more than the key.
        (language == "ru" ? russian(key: key, value: value) ?? russianPlaces["\(key)=\(value)"] : nil)
            ?? (value == "yes" ? key : value).replacingOccurrences(of: "_", with: " ")
    }

    /// - Parameter tag: `key=value`.
    static func russian(tag: String) -> String? {
        let pair = tag.split(separator: "=", maxSplits: 1).map(String.init)
        return pair.count == 2 ? russian(key: pair[0], value: pair[1]) : nil
    }

    static func russian(key: String, value: String) -> String? {
        russianLabels["\(key)=\(value)"] ?? russianExtras["\(key)=\(value)"]
            ?? HideableNames.features["\(key)-\(value)"]
    }
}
