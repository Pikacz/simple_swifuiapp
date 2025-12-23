//
//  TimeFormatter.swift
//  SimpleTvProgrammeApp
//
//  Created by Paweł Czerwiński on 06/01/2026.
//

import Foundation

final class TimeFormatter {
    private let osLayer: OsLayer
    
    private var hourMinuteDateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = .none
        formatter.timeStyle = .short
        return formatter
    }()
    
    init(osLayer: OsLayer) {
        self.osLayer = osLayer
    }
    
    func formatHourMinute(time: TimeInterval) -> String {
        hourMinuteDateFormatter.locale = osLayer.currentLocale()
        return hourMinuteDateFormatter.string(from: Date(timeIntervalSince1970: time))
    }
    
    func formatHourMinuteAccessibility(time: TimeInterval, locale: String) -> String {
        if locale != "pl-PL" {
            return formatHourMinute(time: time)
        }
    
        let calendar = osLayer.currentCalendar()
        let c = calendar.dateComponents([.day, .month, .year, .hour, .minute], from: Date(timeIntervalSince1970: time))

        guard let day = c.day,
              let month = c.month,
              let year = c.year,
              let hour = c.hour,
              let minute = c.minute else {
            return formatHourMinute(time: time)
        }
        
        
        var result = ""

        switch hour {
        case 0:
            result += "Północ"
        case 1:
            result += "Pierwsza"
        case 2:
            result += "Druga"
        case 3:
            result += "Trzecia"
        case 4:
            result += "Czwarta"
        case 5:
            result += "Piąta"
        case 6:
            result += "Szósta"
        case 7:
            result += "Siódma"
        case 8:
            result += "Ósma"
        case 9:
            result += "Dziewiąta"
        case 10:
            result += "Dziesiąta"
        case 11:
            result += "Jedenasta"
        case 12:
            result += "Dwunasta"
        case 13:
            result += "Trzynasta"
        case 14:
            result += "Czternasta"
        case 15:
            result += "Piętnasta"
        case 16:
            result += "Szesnasta"
        case 17:
            result += "Siedemnasta"
        case 18:
            result += "Osiemnasta"
        case 19:
            result += "Dziewiętnasta"
        case 20:
            result += "Dwudziesta"
        case 21:
            result += "Dwudziesta pierwsza"
        case 22:
            result += "Dwudziesta druga"
        case 23:
            result += "Dwudziesta trzecia"
        default:
            return formatHourMinute(time: time)
        }

        switch minute {
        case 0:
            result += " zero zero"
        case 1:
            result += " jeden"
        case 2:
            result += " dwa"
        case 3:
            result += " trzy"
        case 4:
            result += " cztery"
        case 5:
            result += " pięć"
        case 6:
            result += " sześć"
        case 7:
            result += " siedem"
        case 8:
            result += " osiem"
        case 9:
            result += " dziewięć"
        case 10:
            result += " dziesięć"
        case 11:
            result += " jedenaście"
        case 12:
            result += " dwanaście"
        case 13:
            result += " trzynaście"
        case 14:
            result += " czternaście"
        case 15:
            result += " piętnaście"
        case 16:
            result += " szesnaście"
        case 17:
            result += " siedemnaście"
        case 18:
            result += " osiemnaście"
        case 19:
            result += " dziewiętnaście"
        case 20:
            result += " dwadzieścia"
        case 21:
            result += " dwadzieścia jeden"
        case 22:
            result += " dwadzieścia dwa"
        case 23:
            result += " dwadzieścia trzy"
        case 24:
            result += " dwadzieścia cztery"
        case 25:
            result += " dwadzieścia pięć"
        case 26:
            result += " dwadzieścia sześć"
        case 27:
            result += " dwadzieścia siedem"
        case 28:
            result += " dwadzieścia osiem"
        case 29:
            result += " dwadzieścia dziewięć"
        case 30:
            result += " trzydzieści"
        case 31:
            result += " trzydzieści jeden"
        case 32:
            result += " trzydzieści dwa"
        case 33:
            result += " trzydzieści trzy"
        case 34:
            result += " trzydzieści cztery"
        case 35:
            result += " trzydzieści pięć"
        case 36:
            result += " trzydzieści sześć"
        case 37:
            result += " trzydzieści siedem"
        case 38:
            result += " trzydzieści osiem"
        case 39:
            result += " trzydzieści dziewięć"
        case 40:
            result += " czterdzieści"
        case 41:
            result += " czterdzieści jeden"
        case 42:
            result += " czterdzieści dwa"
        case 43:
            result += " czterdzieści trzy"
        case 44:
            result += " czterdzieści cztery"
        case 45:
            result += " czterdzieści pięć"
        case 46:
            result += " czterdzieści sześć"
        case 47:
            result += " czterdzieści siedem"
        case 48:
            result += " czterdzieści osiem"
        case 49:
            result += " czterdzieści dziewięć"
        case 50:
            result += " pięćdziesiąt"
        case 51:
            result += " pięćdziesiąt jeden"
        case 52:
            result += " pięćdziesiąt dwa"
        case 53:
            result += " pięćdziesiąt trzy"
        case 54:
            result += " pięćdziesiąt cztery"
        case 55:
            result += " pięćdziesiąt pięć"
        case 56:
            result += " pięćdziesiąt sześć"
        case 57:
            result += " pięćdziesiąt siedem"
        case 58:
            result += " pięćdziesiąt osiem"
        case 59:
            result += " pięćdziesiąt dziewięć"
        default:
            return formatHourMinute(time: time)
        }

        return result
    }
}
