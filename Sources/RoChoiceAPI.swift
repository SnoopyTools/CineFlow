import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Paths verified against the supplied IPA configuration. Methods, parameters
// and response schemas must be supplied from an authorised API contract.
enum RoChoiceEndpoint: String, CaseIterable, Identifiable {
    case initialize = "api/public/init"
    case categories = "api/type/get_list"
    case channels = "api/channel/get_list"
    case channelDetails = "api/channel/get_info"
    case topics = "api/topic/list"
    case topicTitles = "api/topic/vod_list"
    case changeTopic = "api/topic/change"
    case titleDetails = "api/vod/info_new"
    case search = "api/search/result"
    case suggestions = "api/search/suggest"
    case trending = "api/search/hot_search"
    case filters = "api/search/screen"
    var id: String { rawValue }
    var address: String { "https://rochoice.a5p4y7.com/" + rawValue }
}
