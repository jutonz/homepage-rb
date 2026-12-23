module TurboHelpers
  def wait_for_turbo
    expect(page).not_to have_css("html[aria-busy='true']")
    expect(page).not_to have_css("html[data-turbo-preview]")
    expect(page).not_to have_css("turbo-frame[busy]")
  end

  def turbo_stream_headers
    {
      "Accept" => "text/vnd.turbo-stream.html, text/html, " \
        "application/xhtml+xml"
    }
  end

  def alert_stream
    stream = turbo_streams.first
    [stream[:action], stream[:target], stream[:text]]
  end

  def template_html(stream_content)
    stream_content[%r{<template>(.*)</template>}m, 1]
  end

  def turbo_streams
    response.body.scan(%r{<turbo-stream (.*?)>(.*?)</turbo-stream>}m)
      .map do |attributes, content|
        {
          action: attributes[/action="([^"]*)"/, 1],
          target: attributes[/target="([^"]*)"/, 1],
          text: Capybara.string(template_html(content)).text.squish
        }
      end
  end
end
