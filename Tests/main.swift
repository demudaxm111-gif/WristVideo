import Foundation
let id = "aB_4-678901"
for link in ["https://youtu.be/\(id)?t=20","youtube.com/shorts/\(id)","https://m.youtube.com/watch?x=3&v=\(id)"] {
    assert(Catalog.identifier(link) == id)
}
assert(Catalog.identifier("https://fakeyoutube.com/watch?v=" + id) == nil)
assert(Catalog.identifier("https://youtu.be/xx") == nil)
let fixture = #"var ytInitialData = {"a":[{"videoRenderer":{"videoId":"aB_4-678901","title":{"runs":[{"text":"Кот }"}]},"lengthText":{"simpleText":"0:42"}}},{"videoRenderer":{"videoId":"aB_4-678901"}}]}; next();"#
let list = try Catalog.parse(fixture)
assert(list.count == 1 && list[0].title == "Кот }" && list[0].length == "0:42")
assert((try? Catalog.parse("<html></html>")) == nil)
print("WristVideo tests passed")
