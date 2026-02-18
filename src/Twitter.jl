module Twitter

using Dates
using JSON3
using HTTP

## TODO(florian): Remove EzXML and to JSON using JSON3... (22.06.2023, 11:51)
using EzXML

export Connection
export lookup_users, lookup_tweets, search_tweets_full
export log_write, log_read

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## Types
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
struct Logger
    doc::EzXML.Document

    function Logger(doc)
        root = EzXML.ElementNode("LogEvents")
        EzXML.setroot!(doc, root)
        
        return new(doc)
    end
end

function Logger()
    Logger(EzXML.XMLDocument())
end

struct Connection
    token::String
    logger::Logger
    n_retry::Int64
end

function Connection(token::String)
    Connection(token, Logger(), 5)
end

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## Exported functions
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
function lookup_users(con::Connection, usernames::Vector{String}, parameters::Dict)
    url_base = "https://api.twitter.com/2/users/by?"
    q_users  = string("usernames=", join(usernames, ","))
    q_other  = twitter_parameters_join(parameters)
    
    url_complete = twitter_url_escape(string(url_base, q_users, "&", q_other)) 
    response = twitter_api_call(con, url_complete)

    return Dict("url" => url_complete, "response" => response)
end

function lookup_tweets(con::Connection, tweet_ids::Vector{String}, parameters::Dict)
    url_base = "https://api.twitter.com/2/tweets?"
    q_tweets = string("ids=", join(tweet_ids, ","))
    q_other  = twitter_parameters_join(parameters)
    
    url_complete = twitter_url_escape(string(url_base, q_tweets, "&", q_other))
    response = twitter_api_call(con, url_complete)

    return Dict("url" => url_complete, "response" => response)
end

function search_tweets_full(con::Connection, query::String, parameters::Dict)
    url_base = "https://api.twitter.com/2/tweets/search/all?"
    q_query  = string("query=", query)
    q_other  = twitter_parameters_join(parameters)
    url_complete = twitter_url_escape(string(url_base, q_query, "&", q_other))

    responses_all = []
    url_current = url_complete
    while true
        response_current = twitter_api_call(con, url_current)

        ## Get current metadata:
        next_token = ""
        if haskey(response_current, "meta")
            meta_current = response_current["meta"]

            if haskey(meta_current, "next_token")
                next_token = meta_current["next_token"]
            end
        end

        ## Push everything
        push!(responses_all, Dict("url" => url_current, "response" => response_current))

        ## Prepare next interation:
        if !isempty(next_token)
            url_current = string(url_complete, "&next_token=", next_token)
        else
            break
        end
    end

    return responses_all
end

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## API call
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
function twitter_api_call(con::Connection, url::String)
    t = 0
    status = 0
    ## TODO(florian): How to correctly initialize response here. (13.04.2023, 09:37)
    response = 0
    msg_request = string(now(), " ", url)
    while (status != 200) && (t <= con.n_retry)
        sleep(6.0)
        response = HTTP.request("GET", url, headers=["Authorization" => string("Bearer ", con.token)], status_exception=false)
        
        status = response.status
        t += 1
    end

    if status != 200
        log_data = Pair[
            "time"      => now(),
            "req"       => url,
            "status"    => status,
            "data_bool" => false,
            "meta_bool" => false,
            "data_n"    => 0,
            "tries_n"   => t,
            "error"     => String(response.body),
        ]
        handle_message!(con.logger, "Error", log_data)
        return Dict{String, Any}()
    end

    body_parsed = JSON3.read(response.body, Union{Dict{String,Any}, Array{Dict{String,Any}}})

    log_data = Pair[
        "time"      => now(),
        "req"       => url,
        "status"    => status,
        "data_bool" => haskey(body_parsed, "data"),
        "meta_bool" => haskey(body_parsed, "meta"),
        "data_n"    => haskey(body_parsed, "data") ? length(body_parsed["data"]) : 0,
        "tries_n"   => t,
        "error"     => ""
    ]
    handle_message!(con.logger, "Success", log_data)

    return body_parsed
end

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## Helpers
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
function twitter_parameters_join(parameters::Dict)
    io = IOBuffer()
    
    for (k, v) in parameters
        write(io, string(k, "="))
        (v isa AbstractVector) ? write(io, join(v, ",")) : write(io, v)
        write(io, "&")
    end

    p_string = String(take!(io))

    return p_string[1:(end-1)]
end

function twitter_parse_datetime(d::String)
    DateTime(d[1:(end-5)])
end

function twitter_url_escape(url::String)
    url_complete = replace(url, " " => "%20")
    url_complete = replace(url_complete, "#" => "%23")

    return url_complete
end

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## Logging
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
function handle_message!(l::Logger, msg::String, data::AbstractVector{<:Pair})
    event = ElementNode("event")

    ## Add basic info:
    EzXML.addelement!(event, "msg", msg)

    ## Add keyword arguments:
    node_data = ElementNode("data")
    for (k, v) in data
        EzXML.addelement!(node_data, string(k), string(v))
    end
    link!(event, node_data)

    link!(l.doc.root, event)
    return nothing
end

function log_write(con::Connection, path::String)
    open(path, "w") do io
        prettyprint(io, con.logger.doc)
    end;

    return nothing
end

function log_read(path::String)
    
end

## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
## Module end
## - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - - -
end
