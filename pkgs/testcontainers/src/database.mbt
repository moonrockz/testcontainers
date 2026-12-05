///|
/// Raised when a database setting is not valid.
#derive(Eq, Debug)
pub(all) suberror DatabaseSettingError {
  /// The database name is empty.
  EmptyDatabaseName
  /// The user name is empty.
  EmptyDatabaseUser
  /// The password is empty.
  EmptyDatabasePassword
}

///|
/// The name of a database that a database module creates. It is not empty.
#derive(Eq, Debug)
struct DatabaseName {
  text : String
}

///|
/// Raises `EmptyDatabaseName` for an empty name.
pub fn DatabaseName::DatabaseName(
  text : String,
) -> DatabaseName raise DatabaseSettingError {
  if text.is_empty() {
    raise EmptyDatabaseName
  }
  { text, }
}

///|
pub fn DatabaseName::to_string(self : DatabaseName) -> String {
  self.text
}

///|
pub impl Show for DatabaseName with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The name of the user that a database module creates. It is not empty.
#derive(Eq, Debug)
struct DatabaseUser {
  text : String
}

///|
/// Raises `EmptyDatabaseUser` for an empty name.
pub fn DatabaseUser::DatabaseUser(
  text : String,
) -> DatabaseUser raise DatabaseSettingError {
  if text.is_empty() {
    raise EmptyDatabaseUser
  }
  { text, }
}

///|
pub fn DatabaseUser::to_string(self : DatabaseUser) -> String {
  self.text
}

///|
pub impl Show for DatabaseUser with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The password of the user that a database module creates. It is not empty.
#derive(Eq, Debug)
struct DatabasePassword {
  text : String
}

///|
/// Raises `EmptyDatabasePassword` for an empty password.
pub fn DatabasePassword::DatabasePassword(
  text : String,
) -> DatabasePassword raise DatabaseSettingError {
  if text.is_empty() {
    raise EmptyDatabasePassword
  }
  { text, }
}

///|
pub fn DatabasePassword::to_string(self : DatabasePassword) -> String {
  self.text
}

///|
pub impl Show for DatabasePassword with fn output(self, logger) {
  logger.write_string(self.text)
}
