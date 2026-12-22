import Foundation

/** Korean or English. Every string a person reads is picked with `L` at use time, never kept in a constant. */
public var prefersKorean: Bool = systemPrefersKorean()

/** Korean when it is among the Mac's languages or the region is Korea (many Korean Macs keep English first). */
public func systemPrefersKorean() -> Bool {
  Locale.preferredLanguages.contains { $0.hasPrefix("ko") } || Locale.current.region?.identifier == "KR"
}

public func L(_ ko: String, _ en: String) -> String { prefersKorean ? ko : en }

/** The locale dates are written in: it goes with the language, not with the system. */
public func displayLocale() -> Locale { Locale(identifier: prefersKorean ? "ko_KR" : "en_US") }
