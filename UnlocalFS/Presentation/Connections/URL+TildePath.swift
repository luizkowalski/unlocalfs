import Foundation

extension URL {
    var tildePath: String {
        (path(percentEncoded: false) as NSString).abbreviatingWithTildeInPath
    }
}
