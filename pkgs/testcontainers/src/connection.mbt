///|
let unreserved_url_chars : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"

///|
/// Percent-encodes `text` for one part of a URL, such as a user, a password or a path segment: every UTF-8
/// byte except letters, digits, `-`, `.`, `_` and `~` becomes `%XX`.
pub fn percent_encode(text : String) -> String {
  let builder = StringBuilder()
  let hex = "0123456789ABCDEF"
  for byte in @utf8.encode(text) {
    let code = byte.to_int()
    let c = code.unsafe_to_char()
    if code < 128 && unreserved_url_chars.contains_char(c) {
      builder.write_char(c)
    } else {
      builder.write_char('%')
      builder.write_char(hex[code >> 4].unsafe_to_char())
      builder.write_char(hex[code & 15].unsafe_to_char())
    }
  }
  builder.to_string()
}
