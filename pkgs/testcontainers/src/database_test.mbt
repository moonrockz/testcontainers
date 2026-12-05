///|
test "database settings are not empty" {
  assert_eq(@testcontainers.DatabaseName("a").to_string(), "a")
  assert_eq(@testcontainers.DatabaseUser("a").to_string(), "a")
  assert_eq(
    @testcontainers.DatabasePassword("p@ss/word").to_string(),
    "p@ss/word",
  )
  let name : Result[
    @testcontainers.DatabaseName,
    @testcontainers.DatabaseSettingError,
  ] = Ok(@testcontainers.DatabaseName("")) catch { e => Err(e) }
  assert_eq(name, Err(EmptyDatabaseName))
  let user : Result[
    @testcontainers.DatabaseUser,
    @testcontainers.DatabaseSettingError,
  ] = Ok(@testcontainers.DatabaseUser("")) catch { e => Err(e) }
  assert_eq(user, Err(EmptyDatabaseUser))
  let password : Result[
    @testcontainers.DatabasePassword,
    @testcontainers.DatabaseSettingError,
  ] = Ok(@testcontainers.DatabasePassword("")) catch { e => Err(e) }
  assert_eq(password, Err(EmptyDatabasePassword))
}
