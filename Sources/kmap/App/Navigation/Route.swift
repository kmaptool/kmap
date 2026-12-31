import Foundation

enum Route {
    case none
    case push(Screen)
    case pop
    case popToRoot
    case replace(Screen)
    case quit
}
