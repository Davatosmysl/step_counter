require 'socket'
require 'uri'
require 'yaml/store'

server = TCPServer.new(9999)

# create a YAML store
store = YAML::Store.new("store.yml")

# Ensure the store key exists
store.transaction do
  store[:daily_steps] ||= [{date: "2021-01-01", step_count: "10000"}]
end

# default data
all_data = [{date: "01/01/2021", step_count: "10000"}]

# form template for user input

def daily_step_form
  <<~STR
    <form action="/add/data" method="post" enctype="application/x-www-form-urlencoded">
      <p><label>Date <input type="date" name="date"></label></p>
      <p><label>Step Count <input type="number" name="step_count"></label></p>
      <p><button>Submit daily data</button></p>
    </form>
  STR
end

loop do
  client = server.accept
  
  # Accept an HTTP request and parse it
  request_line = client.readline
  method_token, target, version_number = request_line.split
  puts "Received a #{method_token} request to #{target} with #{version_number}"

  # decide what to respond
  # Default response (prevents nils)
  status_code       = "404 Not Found"
  response_message  = "<h1>404 Not Found</h1>"

  case [method_token, target]
  when ["GET", "/show/data"]
    status_code = "200 OK"

    # display form and data hash
    response_message = "<h1>Daily Steps Tracker</h1>" << daily_step_form
    response_message << "<ul>"

    # Read data from file
    all_data = []
    store.transaction do 
      all_data = store[:daily_steps] || []
    end


    all_data.each do |daily_data|
      date = daily_data[:date] || daily_data["date"]
      steps = daily_data[:step_count] || daily_data["step_count"]
      response_message << "<li> On <b>#{date}</b>, I walked #{steps} steps! </li>"
    end
    response_message << "</ul>"

  when ["POST", "/add/data"]
    status_code = "303 See Other"
    response_message = ""

    # Extract the headers from the request
    headers = {}
    while true
      line = client.readline
      break if line == "\r\n"
      header_name, value = line.split(":",2)
      headers[header_name.downcase] = value.strip
    end
    # Attain the content length header
    body = client.read(headers['content-length'].to_i)

    # Decode it
    
    new_daily_data = URI.decode_www_form(body).to_h

    # write user input to file
    
    store.transaction do
      store[:daily_steps] << new_daily_data.transform_keys(&:to_sym)
    end

    # Store decoded content
    
    all_data << new_daily_data.transform_keys(&:to_sym)
  
  when ["GET", "/favicon.ico"]
    # Avoid crashing on the automatic favicon request
    status_code = "204 No Content"
    response_message = ""  # no body

  end

  # construct the HTP response
  
headers_out = [
  "HTTP/1.1 #{status_code}",
  "Content-Type: text/html"
]
headers_out << "Location: /show/data" if status_code.start_with?("303")
headers_out << "Content-Length: #{response_message.bytesize}"
http_response = headers_out.join("\r\n") + "\r\n\r\n" + response_message
client.write(http_response)

#return the HTTP response to client
client.puts(http_response)
client.close
end