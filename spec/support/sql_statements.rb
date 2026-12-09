module SqlStatements
  def sql_during(&block)
    statements = []
    counter = ->(*_, payload) { statements << payload[:sql] }
    ActiveSupport::Notifications.subscribed(
      counter, "sql.active_record", &block
    )
    statements
  end
end
