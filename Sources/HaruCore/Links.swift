// Links in a line of text: a web address typed or pasted as it is becomes one, and the sites a researcher links
// to most are told apart by their host, so the list can draw a small mark beside them.
import Foundation

/** A web address found in a text: what was typed (`text`) and where it leads (`url`, with a scheme). */
public struct BareLink: Equatable {
  public let range: Range<String.Index>
  public let text: String
  public let url: String
}

private let linkPattern = try! NSRegularExpression(pattern: "(?:https?://|www\\.)[A-Za-z0-9\\-._~:/?#@!$&()*+,;=%]+", options: [.caseInsensitive])

/**
 * The addresses written out in `s` ("https://…", "http://…", "www.…"), in order. An address is ASCII only, so
 * a Korean particle straight after it ("https://a.com에서") is left out, and so is the punctuation that ends a
 * sentence or closes a bracket around it. One that is already part of Markdown (`[name](address)`, `<address>`,
 * `` `code` ``) is not counted: Markdown draws those itself.
 */
public func bareLinks(in s: String) -> [BareLink] {
  let ns = s as NSString
  var found: [BareLink] = []
  for m in linkPattern.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
    var text = ns.substring(with: m.range)
    // what ends the sentence, not the address
    while let last = text.last {
      if ".,;:!?*_~'".contains(last) { text.removeLast() }
      else if last == ")" && text.filter({ $0 == ")" }).count > text.filter({ $0 == "(" }).count { text.removeLast() }
      else { break }
    }
    let www = text.lowercased().hasPrefix("www.")
    // "www." alone, or "http://" with nothing after it, is not an address
    let rest = www ? text.dropFirst(4) : text.drop { $0 != "/" }.dropFirst(2)
    guard let first = rest.first, first.isLetter || first.isNumber, !www || rest.contains(".") else { continue }
    // in the middle of a word or of another address, or already Markdown's
    func char(_ back: Int) -> Character? { m.range.location >= back ? Character(ns.substring(with: NSRange(location: m.range.location - back, length: 1))) : nil }
    if let c = char(1) {
      if c.isASCII && (c.isLetter || c.isNumber) || "/.@-_=<[".contains(c) { continue }
      if c == "(" && char(2) == "]" { continue }
    }
    if ns.substring(to: m.range.location).filter({ $0 == "`" }).count % 2 == 1 { continue }
    guard let r = Range(NSRange(location: m.range.location, length: (text as NSString).length), in: s) else { continue }
    found.append(BareLink(range: r, text: text, url: www ? "https://" + text : text))
  }
  return found
}

/**
 * `s` with each bare address written as a Markdown link (`[address](<address>)`), so that reading it as Markdown
 * gives a link whose text is the address just as it was typed.
 */
public func autolinked(_ s: String) -> String {
  var out = s
  for l in bareLinks(in: s).reversed() {
    var shown = ""
    for c in l.text { shown += "\\*_[]`~".contains(c) ? "\\\(c)" : String(c) }
    out.replaceSubrange(l.range, with: "[\(shown)](<\(l.url)>)")
  }
  return out
}

/** The sites a link gets a mark for. */
public enum LinkSite: Equatable {
  /** github.com and its gists */
  case github
  /** where papers are read: arXiv, a DOI, bioRxiv, OpenReview, PubMed… */
  case paper
  /** a video call: Zoom, Google Meet, Teams */
  case meeting
}

private let siteHosts: [(LinkSite, [String])] = [
  (.github, ["github.com"]),
  (.paper, ["arxiv.org", "doi.org", "biorxiv.org", "medrxiv.org", "openreview.net", "pubmed.ncbi.nlm.nih.gov", "aclanthology.org"]),
  (.meeting, ["zoom.us", "meet.google.com", "teams.microsoft.com"]),
]

/** Which of those sites `url` leads to, by its host: the site itself or a part of it ("gist.github.com"), never a look-alike. */
public func linkSite(_ url: String) -> LinkSite? {
  guard let host = URL(string: url)?.host?.lowercased() else { return nil }
  return siteHosts.first { $0.1.contains { host == $0 || host.hasSuffix("." + $0) } }?.0
}

/** Whether a click may open `url`: web pages and mail only, never a file or another app's own scheme. */
public func linkOpens(_ url: String) -> Bool {
  ["http", "https", "mailto"].contains(URL(string: url)?.scheme?.lowercased() ?? "")
}
