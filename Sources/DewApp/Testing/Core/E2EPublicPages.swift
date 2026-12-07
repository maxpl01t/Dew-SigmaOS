#if DEW_HARNESS_BUNDLE
@testable import Dew
#endif
import Foundation

/// Twenty public pages of many kinds (docs, articles, news), for timing reads of real pages (Hindsight's cost, Dew
/// Agent's reads).
enum E2EPublicPages {
  static let sites: [(name: String, url: String)] = [
    ("wikipedia", "https://en.wikipedia.org/wiki/Web_browser"),
    ("mdn", "https://developer.mozilla.org/en-US/docs/Web/API/Document/DOMContentLoaded_event"),
    ("python-docs", "https://docs.python.org/3/tutorial/introduction.html"),
    ("apple-docs", "https://developer.apple.com/documentation/swiftui"),
    ("react-dev", "https://react.dev/learn"),
    ("go-doc", "https://go.dev/doc/effective_go"),
    ("rust-book", "https://doc.rust-lang.org/book/ch04-01-what-is-ownership.html"),
    ("web-dev", "https://web.dev/articles/dom-size-and-interactivity"),
    ("chrome-devtools", "https://developer.chrome.com/docs/devtools/overview"),
    ("kubernetes", "https://kubernetes.io/docs/concepts/overview/"),
    ("github-docs", "https://docs.github.com/en/get-started/start-your-journey/hello-world"),
    ("martin-fowler", "https://martinfowler.com/articles/microservices.html"),
    ("paul-graham", "https://paulgraham.com/greatwork.html"),
    ("css-tricks", "https://css-tricks.com/snippets/css/a-guide-to-flexbox/"),
    ("ms-learn", "https://learn.microsoft.com/en-us/dotnet/csharp/tour-of-csharp/"),
    ("guardian", "https://www.theguardian.com/news/2018/mar/17/cambridge-analytica-facebook-influence-us-election"),
    ("cloudflare-blog", "https://blog.cloudflare.com/how-to-receive-a-million-packets/"),
    ("nasa", "https://science.nasa.gov/mars/"),
    ("nature", "https://www.nature.com/articles/d41586-023-00340-6"),
    ("npr", "https://www.npr.org/sections/technology/"),
  ]
}
