import Foundation

/// Supabase 접속 정보 — web/config.js 와 같은 값입니다.
/// publishable(anon) 키는 공개되어도 되는 키입니다. secret 키는 절대 넣지 마세요.
enum Config {
    static let supabaseURL = URL(string: "https://aeivpynpmwbkmbmoxose.supabase.co")!
    static let apiKey = "sb_publishable_cipAViTKV9DrQIlMeZiRAg_83EiQuVQ"
    static let defaultFlight = "DEMO"
}
