using Twitter
using Dates
using Test
using JSON3

## Setup:
con = Connection(ENV["TWITTER_TOKEN"];)

tweet_params_all = Dict(
    "expansions"   => String["attachments.poll_ids", "attachments.media_keys", "author_id", "edit_history_tweet_ids", "entities.mentions.username", "geo.place_id", "in_reply_to_user_id", "referenced_tweets.id", "referenced_tweets.id.author_id"],
    "media.fields" => String["duration_ms", "height", "media_key", "preview_image_url", "type", "url", "width", "public_metrics", "alt_text", "variants"],
    "place.fields" => String["contained_within", "country", "country_code", "full_name", "geo", "id", "name", "place_type"],
    "poll.fields"  => String["duration_minutes", "end_datetime", "id", "options", "voting_status"],
    "tweet.fields" => String["attachments", "author_id", "context_annotations", "conversation_id", "created_at", "edit_controls", "entities", "geo", "id", "in_reply_to_user_id", "lang", "public_metrics", "possibly_sensitive", "referenced_tweets", "reply_settings", "source", "text", "withheld"],
    "user.fields"  => String["created_at", "description", "entities", "id", "location", "name", "pinned_tweet_id", "profile_image_url", "protected", "public_metrics", "url", "username", "verified", "verified_type", "withheld"]
)

params_time = Dict(
    "start_time"  => "2023-01-01T00:00:00Z",
    "end_time"    => "2023-06-21T23:00:59Z",
    "max_results" => "25"
)

test_path = joinpath(pwd(), "test", "testdata.json")
test_log  = joinpath(pwd(), "test", "testlog.xml")
data_test = search_tweets_full(con, "from:RevEconStudies", merge(tweet_params_all, params_time))

## Save data:
JSON3.write(test_path, data_test)

## Save logger:
log_write(con, test_log)
