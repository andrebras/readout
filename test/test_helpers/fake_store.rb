# Stands in for the ClickHouse client: records every query with its bindings and answers with the
# rows the block returns for that SQL (no rows by default).
class FakeStore
  attr_reader :queries

  def initialize(&rows)
    @rows = rows || ->(_sql) { [] }
    @queries = []
  end

  def select(sql, bindings = {})
    @queries << [ sql, bindings ]
    @rows.call(sql)
  end
end
