import Foundation

enum RezkaError: LocalizedError {
    case loginRequired
    case badStatus(Int)
    case parsing(String)
    case site(String)
    case noStreams

    var errorDescription: String? {
        switch self {
        case .loginRequired:
            String(localized: "Нужно войти в аккаунт HDrezka.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
        case let .badStatus(code):
            String(localized: "Сервер ответил ошибкой \(code). Попробуйте позже или смените зеркало в настройках.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
        case let .parsing(what):
            String(localized: "Не удалось разобрать ответ сайта (\(what)). Возможно, изменилась вёрстка.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
        case let .site(message):
            message
        case .noStreams:
            String(localized: "Для этой озвучки нет доступных видео. Попробуйте другую озвучку.", bundle: AppLanguage.bundle, locale: AppLanguage.locale)
        }
    }
}
