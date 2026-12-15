defmodule NetLab.Progress do
  @moduledoc """
  Pure functional domain module for the browser-persisted `nol:progress:v1` document
  (`docs/ARCHITECTURE.md` §6).

  The server never stores progress in a database or global process; each LiveView
  holds the client's current document in socket assigns after `"progress:loaded"`,
  computes immutable updates and deltas here, and pushes `"progress:save"` or
  `"progress:replace"` back to the browser `Progress` hook.

  ## Leitner Scheduling
  Boxes `1..5` use intervals `1, 2, 4, 8, 16` days:
    * Unseen items start at box `0`; consecutive correct reviews advance
      `0 -> 1 (+1d) -> 2 (+2d) -> 3 (+4d) -> 4 (+8d) -> 5 (+16d)`.
    * Any incorrect review resets the item to box `1` (`+1d`).
  """

  import Bitwise, only: [bsl: 2]

  alias NetLab.Content
  alias NetLab.Content.Topic

  @current_version 1
  @leitner_max_box 5
  @valid_why ~w(correct partly wrong)
  @valid_langs ~w(en es)

  @type doc :: %{
          String.t() => term()
        }

  @doc """
  Returns the current progress schema version (`1`).
  """
  @spec current_version() :: pos_integer()
  def current_version, do: @current_version

  @doc """
  Returns a fresh, empty `version: 1` progress document.
  """
  @spec new(String.t()) :: doc()
  def new(lang \\ "en") do
    clean_lang = if lang in @valid_langs, do: lang, else: "en"

    %{
      "version" => @current_version,
      "lang" => clean_lang,
      "exercises" => %{},
      "generated" => %{},
      "notation" => %{},
      "flashcards" => %{},
      "exams" => [],
      "code_lab" => %{},
      "last_visited" => nil
    }
  end

  @doc """
  Returns the Leitner review interval in days for `box` in `1..5`:
  `1 => 1`, `2 => 2`, `3 => 4`, `4 => 8`, `5 => 16`.
  """
  @spec leitner_interval_days(1..5) :: pos_integer()
  def leitner_interval_days(box) when is_integer(box) and box >= 1 and box <= @leitner_max_box do
    bsl(1, box - 1)
  end

  # ==========================================================================
  # 1. Validation, Migration & JSON Import/Export
  # ==========================================================================

  @doc """
  Validates, migrates (from `v0` / legacy unversioned maps), and normalises a decoded
  map into `{:ok, doc, meta}` (where `meta.migrated?` indicates a version upgrade)
  or `{:error, reason}` if structurally invalid.
  """
  @spec validate_and_migrate(term(), String.t()) ::
          {:ok, doc(), %{migrated?: boolean(), from_version: integer() | nil}}
          | {:error, atom()}
  def validate_and_migrate(raw, fallback_lang \\ "en")

  def validate_and_migrate(raw, fallback_lang) when is_map(raw) do
    raw_str = stringify_top_keys(raw)
    ver = Map.get(raw_str, "version")

    cond do
      is_nil(ver) or ver == 0 ->
        case migrate_v0_to_v1(raw_str, fallback_lang) do
          {:ok, migrated} ->
            {:ok, migrated,
             %{migrated?: has_any_legacy_data?(raw_str, ver), from_version: ver || 0}}

          {:error, reason} ->
            {:error, reason}
        end

      ver == @current_version ->
        case normalize_v1(raw_str, fallback_lang) do
          {:ok, clean} -> {:ok, clean, %{migrated?: false, from_version: 1}}
          {:error, reason} -> {:error, reason}
        end

      is_integer(ver) and ver > @current_version ->
        {:error, :unsupported_future_version}

      true ->
        {:error, :invalid_version}
    end
  end

  def validate_and_migrate(_non_map, _fallback_lang), do: {:error, :not_an_object}

  @doc """
  Parses and validates a raw JSON string for the Progress Import flow.
  Rejects malformed JSON, non-object JSON, or invalid sections with descriptive atoms.
  """
  @spec import_json(String.t(), String.t()) ::
          {:ok, doc(), %{migrated?: boolean()}} | {:error, atom()}
  def import_json(json_str, fallback_lang \\ "en")

  def import_json(json_str, fallback_lang) when is_binary(json_str) do
    trimmed = String.trim(json_str)

    if trimmed == "" do
      {:error, :empty_json}
    else
      case Jason.decode(trimmed) do
        {:ok, decoded} when is_map(decoded) ->
          if looks_like_progress_object?(decoded) do
            case validate_and_migrate(decoded, fallback_lang) do
              {:ok, doc, meta} -> {:ok, doc, %{migrated?: meta.migrated?}}
              {:error, reason} -> {:error, reason}
            end
          else
            {:error, :missing_progress_fields}
          end

        {:ok, _non_map} ->
          {:error, :not_an_object}

        {:error, _} ->
          {:error, :corrupt_json}
      end
    end
  end

  def import_json(_, _), do: {:error, :empty_json}

  @doc """
  Encodes a normalised progress document as pretty-printed JSON for download.
  """
  @spec export_json(doc()) :: String.t()
  def export_json(doc) when is_map(doc) do
    {:ok, clean, _} = validate_and_migrate(doc, Map.get(doc, "lang", "en"))
    Jason.encode!(clean, pretty: true)
  end

  defp looks_like_progress_object?(map) when is_map(map) do
    str_map = stringify_top_keys(map)

    known_keys =
      ~w(version lang exercises generated notation flashcards exams code_lab last_visited items scores)

    Enum.any?(known_keys, &Map.has_key?(str_map, &1))
  end

  defp has_any_legacy_data?(raw_str, ver) do
    ver == 0 or
      Enum.any?(
        ~w(exercises generated notation flashcards exams code_lab items scores last_visited),
        &Map.has_key?(raw_str, &1)
      )
  end

  defp migrate_v0_to_v1(raw, fallback_lang) do
    with :ok <- validate_optional_map(raw, "exercises", :invalid_exercises),
         :ok <- validate_optional_map(raw, "items", :invalid_exercises),
         :ok <- validate_optional_map(raw, "scores", :invalid_exercises) do
      # v0 may use `items` or `scores` for exercises, or partial v1 keys without version
      exercises_src =
        cond do
          is_map(raw["exercises"]) ->
            raw["exercises"]

          is_map(raw["items"]) ->
            raw["items"]

          is_map(raw["scores"]) ->
            Map.new(raw["scores"], fn {k, v} ->
              {to_string(k), %{"attempts" => 1, "best" => clamp_score(v)}}
            end)

          true ->
            %{}
        end

      candidate = %{
        "version" => @current_version,
        "lang" => Map.get(raw, "lang", fallback_lang),
        "exercises" => exercises_src,
        "generated" => Map.get(raw, "generated", %{}),
        "notation" => Map.get(raw, "notation", %{}),
        "flashcards" => Map.get(raw, "flashcards", %{}),
        "exams" => Map.get(raw, "exams", []),
        "code_lab" => Map.get(raw, "code_lab", %{}),
        "last_visited" => Map.get(raw, "last_visited")
      }

      normalize_v1(candidate, fallback_lang)
    end
  end

  defp validate_optional_map(map, key, error_atom) do
    case Map.fetch(map, key) do
      :error -> :ok
      {:ok, nil} -> :ok
      {:ok, val} when is_map(val) -> :ok
      {:ok, _other} -> {:error, error_atom}
    end
  end

  defp normalize_v1(raw, fallback_lang) do
    with {:ok, exercises} <- normalize_exercises_map(Map.get(raw, "exercises", %{})),
         {:ok, generated} <- normalize_generated_map(Map.get(raw, "generated", %{})),
         {:ok, notation} <- normalize_leitner_map(Map.get(raw, "notation", %{})),
         {:ok, flashcards} <- normalize_leitner_map(Map.get(raw, "flashcards", %{})),
         {:ok, exams} <- normalize_exams_list(Map.get(raw, "exams", [])),
         {:ok, code_lab} <- normalize_code_lab_map(Map.get(raw, "code_lab", %{})) do
      lang =
        case Map.get(raw, "lang") do
          l when l in @valid_langs -> l
          _ -> if(fallback_lang in @valid_langs, do: fallback_lang, else: "en")
        end

      last_visited = normalize_last_visited(Map.get(raw, "last_visited"))

      {:ok,
       %{
         "version" => @current_version,
         "lang" => lang,
         "exercises" => exercises,
         "generated" => generated,
         "notation" => notation,
         "flashcards" => flashcards,
         "exams" => exams,
         "code_lab" => code_lab,
         "last_visited" => last_visited
       }}
    end
  end

  defp normalize_exercises_map(map) when is_map(map) do
    cleaned =
      Enum.reduce(map, %{}, fn {k, v}, acc ->
        key = to_string(k)

        if is_map(v) and valid_item_key?(key) do
          sv = stringify_top_keys(v)
          attempts = non_neg_int(sv["attempts"], 1)
          best = clamp_score(sv["best"] || sv["score"] || 0.0)
          last_score = clamp_score(sv["last_score"] || best)
          seconds = non_neg_int(sv["seconds"], 0)
          hints = non_neg_int(sv["hints"], 0)
          last_date = normalize_iso_date(sv["last"])
          why = if sv["why"] in @valid_why, do: sv["why"], else: nil

          entry =
            %{
              "attempts" => max(attempts, 1),
              "best" => best,
              "last_score" => last_score,
              "last" => last_date,
              "seconds" => seconds,
              "hints" => hints
            }
            |> maybe_put_non_nil("why", why)

          Map.put(acc, key, entry)
        else
          acc
        end
      end)

    {:ok, cleaned}
  end

  defp normalize_exercises_map(_), do: {:error, :invalid_exercises}

  defp normalize_generated_map(map) when is_map(map) do
    cleaned =
      Enum.reduce(map, %{}, fn {k, v}, acc ->
        key = to_string(k)

        if is_map(v) and valid_item_key?(key) do
          sv = stringify_top_keys(v)
          attempts = non_neg_int(sv["attempts"], 0)
          correct = min(non_neg_int(sv["correct"], 0), max(attempts, 0))
          seconds = non_neg_int(sv["seconds"], 0)
          last_date = normalize_iso_date(sv["last"])

          entry =
            %{
              "attempts" => attempts,
              "correct" => correct,
              "seconds" => seconds
            }
            |> maybe_put_non_nil("last", last_date)

          Map.put(acc, key, entry)
        else
          acc
        end
      end)

    {:ok, cleaned}
  end

  defp normalize_generated_map(_), do: {:error, :invalid_generated}

  defp normalize_leitner_map(map) when is_map(map) do
    cleaned =
      Enum.reduce(map, %{}, fn {k, v}, acc ->
        key = to_string(k)

        if is_map(v) and valid_item_key?(key) do
          sv = stringify_top_keys(v)
          box = clamp_int(sv["box"], 1, @leitner_max_box, 1)
          due = normalize_iso_date(sv["due"]) || Date.to_iso8601(Date.utc_today())
          reviews = non_neg_int(sv["reviews"], 1)
          last = normalize_iso_date(sv["last"])

          entry =
            %{
              "box" => box,
              "due" => due,
              "reviews" => reviews
            }
            |> maybe_put_non_nil("last", last)

          Map.put(acc, key, entry)
        else
          acc
        end
      end)

    {:ok, cleaned}
  end

  defp normalize_leitner_map(_), do: {:error, :invalid_leitner}

  defp normalize_exams_list(list) when is_list(list) do
    cleaned =
      list
      |> Enum.filter(&is_map/1)
      |> Enum.take(200)
      |> Enum.map(fn item ->
        sv = stringify_top_keys(item)

        %{
          "date" => normalize_iso_date(sv["date"]) || Date.to_iso8601(Date.utc_today()),
          "problems" => max(non_neg_int(sv["problems"], 1), 1),
          "score" => non_neg_float(sv["score"], 0.0),
          "seconds" => non_neg_int(sv["seconds"], 0)
        }
      end)

    {:ok, cleaned}
  end

  defp normalize_exams_list(_), do: {:error, :invalid_exams}

  defp normalize_code_lab_map(map) when is_map(map) do
    cleaned =
      Enum.reduce(map, %{}, fn {k, v}, acc ->
        key = to_string(k)

        if is_map(v) and valid_item_key?(key) do
          sv = stringify_top_keys(v)

          entry =
            %{
              "passed" => sv["passed"] == true
            }
            |> maybe_put_non_nil("last", normalize_iso_date(sv["last"]))
            |> maybe_put_non_nil(
              "solution_viewed",
              if(sv["solution_viewed"] == true, do: true, else: nil)
            )

          Map.put(acc, key, entry)
        else
          acc
        end
      end)

    {:ok, cleaned}
  end

  defp normalize_code_lab_map(_), do: {:error, :invalid_code_lab}

  defp normalize_last_visited(path) when is_binary(path) do
    trimmed = String.trim(path)

    if String.starts_with?(trimmed, "/topics/") and String.length(trimmed) <= 240 do
      trimmed
    else
      nil
    end
  end

  defp normalize_last_visited(_), do: nil

  # ==========================================================================
  # 2. Recording Events & Building Deltas
  # ==========================================================================

  @doc """
  Records a visit to a topic or practice path, returning `{updated_doc, delta}`.
  Strips `?lang=...` so resuming always uses the user's active locale.
  """
  @spec record_last_visited(doc(), String.t()) :: {doc(), map()}
  def record_last_visited(doc, path_or_uri) when is_map(doc) and is_binary(path_or_uri) do
    clean_path = strip_lang_param(path_or_uri)

    case normalize_last_visited(clean_path) do
      nil ->
        {doc, %{}}

      valid_path ->
        if Map.get(doc, "last_visited") == valid_path do
          {doc, %{}}
        else
          {Map.put(doc, "last_visited", valid_path), %{"last_visited" => valid_path}}
        end
    end
  end

  @doc """
  Records or updates a static exercise attempt (`"topic_slug/exercise_id"`).

  `params` supports:
    * `:score` — float in `0.0..1.0`
    * `:new_attempt?` — boolean (`true` on first submission in a session)
    * `:seconds_delta` — non-negative seconds spent since previous sync in this session
    * `:hints` — total hints revealed in this session
    * `:why` — `"correct" | "partly" | "wrong" | nil`
    * `:today` — `Date.t()` (defaults to `Date.utc_today()`)
  """
  @spec record_exercise(doc(), String.t(), map()) :: {doc(), map()}
  def record_exercise(doc, key, params) when is_map(doc) and is_binary(key) do
    today_iso = date_iso(Map.get(params, :today))
    exercises = Map.get(doc, "exercises", %{})
    prev = Map.get(exercises, key)

    score = clamp_score(Map.get(params, :score, (prev && prev["last_score"]) || 0.0))
    new_attempt? = Map.get(params, :new_attempt?, false)
    sec_delta = non_neg_int(Map.get(params, :seconds_delta, 0), 0)
    hints = non_neg_int(Map.get(params, :hints, (prev && prev["hints"]) || 0), 0)
    why = Map.get(params, :why, prev && prev["why"])

    prev_attempts = if prev, do: non_neg_int(prev["attempts"], 1), else: 0
    attempts = if new_attempt? or is_nil(prev), do: prev_attempts + 1, else: max(prev_attempts, 1)
    best = if prev, do: max(clamp_score(prev["best"]), score), else: score
    total_seconds = if(prev, do: non_neg_int(prev["seconds"], 0), else: 0) + sec_delta

    entry =
      %{
        "attempts" => attempts,
        "best" => best,
        "last_score" => score,
        "last" => today_iso,
        "seconds" => total_seconds,
        "hints" => hints
      }
      |> maybe_put_non_nil("why", if(why in @valid_why, do: why, else: nil))

    updated_doc = Map.put(doc, "exercises", Map.put(exercises, key, entry))
    delta = %{"exercises" => %{key => entry}}
    {updated_doc, delta}
  end

  @doc """
  Records a generated problem attempt (`"topic_slug/generator_spec_id"`).
  """
  @spec record_generated(doc(), String.t(), map()) :: {doc(), map()}
  def record_generated(doc, key, params) when is_map(doc) and is_binary(key) do
    today_iso = date_iso(Map.get(params, :today))
    gen_map = Map.get(doc, "generated", %{})
    prev = Map.get(gen_map, key)

    new_attempt? = Map.get(params, :new_attempt?, false)
    newly_solved? = Map.get(params, :newly_solved?, false)
    sec_delta = non_neg_int(Map.get(params, :seconds_delta, 0), 0)

    prev_attempts = if prev, do: non_neg_int(prev["attempts"], 0), else: 0
    prev_correct = if prev, do: non_neg_int(prev["correct"], 0), else: 0
    prev_seconds = if prev, do: non_neg_int(prev["seconds"], 0), else: 0

    attempts = if new_attempt? or prev_attempts == 0, do: prev_attempts + 1, else: prev_attempts
    correct = min(attempts, prev_correct + if(newly_solved?, do: 1, else: 0))

    entry = %{
      "attempts" => attempts,
      "correct" => correct,
      "seconds" => prev_seconds + sec_delta,
      "last" => today_iso
    }

    updated_doc = Map.put(doc, "generated", Map.put(gen_map, key, entry))
    delta = %{"generated" => %{key => entry}}
    {updated_doc, delta}
  end

  @doc """
  Updates the Leitner box (`1..5`, intervals `1, 2, 4, 8, 16` days) for a notation item
  (`section = "notation"`) or concept flashcard (`section = "flashcards"`).
  """
  @spec record_leitner_review(doc(), String.t(), String.t(), boolean(), Date.t()) ::
          {doc(), map()}
  def record_leitner_review(doc, section, key, remembered?, today \\ Date.utc_today())
      when section in ["notation", "flashcards"] and is_binary(key) and is_boolean(remembered?) do
    bucket = Map.get(doc, section, %{})
    prev = Map.get(bucket, key)
    prev_box = if prev, do: clamp_int(prev["box"], 1, @leitner_max_box, 0), else: 0
    prev_reviews = if prev, do: non_neg_int(prev["reviews"], 0), else: 0

    next_box =
      if remembered? do
        min(prev_box + 1, @leitner_max_box)
      else
        1
      end

    due_date = Date.add(today, leitner_interval_days(next_box))

    entry = %{
      "box" => next_box,
      "due" => Date.to_iso8601(due_date),
      "reviews" => prev_reviews + 1,
      "last" => Date.to_iso8601(today)
    }

    updated_doc = Map.put(doc, section, Map.put(bucket, key, entry))
    delta = %{section => %{key => entry}}
    {updated_doc, delta}
  end

  @doc """
  Appends a completed exam simulation summary to `doc["exams"]` (ready for Phase F4).
  """
  @spec record_exam(doc(), map()) :: {doc(), map()}
  def record_exam(doc, exam_summary) when is_map(doc) and is_map(exam_summary) do
    entry = %{
      "date" => date_iso(Map.get(exam_summary, :date) || Map.get(exam_summary, "date")),
      "problems" => max(non_neg_int(exam_summary[:problems] || exam_summary["problems"], 1), 1),
      "score" => non_neg_float(exam_summary[:score] || exam_summary["score"], 0.0),
      "seconds" => non_neg_int(exam_summary[:seconds] || exam_summary["seconds"], 0)
    }

    exams = [entry | Map.get(doc, "exams", [])] |> Enum.take(200)
    {Map.put(doc, "exams", exams), %{"exams" => exams}}
  end

  @doc """
  Records a Code Lab exercise test result (`"topic_slug/code_id"`).
  """
  @spec record_code_lab(doc(), String.t(), boolean(), Date.t()) :: {doc(), map()}
  def record_code_lab(doc, key, passed?, today \\ Date.utc_today())
      when is_map(doc) and is_binary(key) and is_boolean(passed?) do
    bucket = Map.get(doc, "code_lab", %{})
    prev = Map.get(bucket, key)
    ever_passed? = passed? or (prev && prev["passed"] == true) || false
    viewed? = (prev && prev["solution_viewed"] == true) || false

    entry =
      %{
        "passed" => ever_passed?,
        "last" => Date.to_iso8601(today)
      }
      |> maybe_put_non_nil("solution_viewed", if(viewed?, do: true, else: nil))

    {Map.put(doc, "code_lab", Map.put(bucket, key, entry)), %{"code_lab" => %{key => entry}}}
  end

  @doc """
  Records that the user revealed the reference solution for a Code Lab exercise.
  """
  @spec record_code_lab_solution_viewed(doc(), String.t(), Date.t()) :: {doc(), map()}
  def record_code_lab_solution_viewed(doc, key, today \\ Date.utc_today())
      when is_map(doc) and is_binary(key) do
    bucket = Map.get(doc, "code_lab", %{})
    prev = Map.get(bucket, key)
    ever_passed? = (prev && prev["passed"] == true) || false

    entry = %{
      "passed" => ever_passed?,
      "solution_viewed" => true,
      "last" => Date.to_iso8601(today)
    }

    {Map.put(doc, "code_lab", Map.put(bucket, key, entry)), %{"code_lab" => %{key => entry}}}
  end

  # ==========================================================================
  # 3. Analytics, Due Cards, Weak-Spot Ordering & Resume Resolution
  # ==========================================================================

  @doc """
  Determines the practice status (`"new" | "failed" | "solved"`) and display metrics
  for a catalog item (`%{kind: :static | :generated, key: "slug/id"}`).
  """
  @spec item_status(doc(), map()) :: %{
          status: String.t(),
          attempts: non_neg_integer(),
          score: float() | nil,
          last: String.t() | nil
        }
  def item_status(doc, %{kind: :static, key: key}) do
    case get_in(doc, ["exercises", key]) do
      nil ->
        %{status: "new", attempts: 0, score: nil, last: nil}

      entry ->
        best = clamp_score(entry["best"])
        status = if best >= 0.9999, do: "solved", else: "failed"

        %{
          status: status,
          attempts: non_neg_int(entry["attempts"], 1),
          score: best,
          last: entry["last"]
        }
    end
  end

  def item_status(doc, %{kind: :generated, key: key}) do
    case get_in(doc, ["generated", key]) do
      nil ->
        %{status: "new", attempts: 0, score: nil, last: nil}

      %{"attempts" => att} when att <= 0 ->
        %{status: "new", attempts: 0, score: nil, last: nil}

      entry ->
        att = non_neg_int(entry["attempts"], 1)
        corr = non_neg_int(entry["correct"], 0)
        ratio = Float.round(corr / max(att, 1), 4)
        status = if corr > 0, do: "solved", else: "failed"
        %{status: status, attempts: att, score: ratio, last: entry["last"]}
    end
  end

  @doc """
  Orders practice catalog items with **weak spots first** (`docs/SPEC.md` §4.6):
    1. Attempted items with `score < 1.0` (lowest score first, then oldest `last` date)
    2. Never-seen items (`"new"` — not seen for the longest time, in course order)
    3. Mastered items (`score == 1.0`, oldest `last` date first)
  """
  @spec sort_weak_spots_first([map()], doc()) :: [map()]
  def sort_weak_spots_first(items, doc) when is_list(items) and is_map(doc) do
    items
    |> Enum.with_index()
    |> Enum.sort_by(fn {item, idx} ->
      info = item_status(doc, item)

      cond do
        info.status == "failed" ->
          {0, info.score || 0.0, info.last || "0000-00-00", idx}

        info.status == "new" ->
          {1, 0.0, "0000-00-00", idx}

        true ->
          {2, info.score || 1.0, info.last || "0000-00-00", idx}
      end
    end)
    |> Enum.map(&elem(&1, 0))
  end

  @doc """
  Returns the Leitner state (`%{box: 0..5, due: iso | nil, due?: boolean, status: :new | :due | :scheduled}`)
  for a flashcard or notation item key (`"slug/id"`).

  Unseen items (`box == 0`) and items with `due <= today_iso` are marked `due?: true`.
  """
  @spec card_leitner_state(doc(), :concept | :notation, String.t(), Date.t()) :: %{
          box: 0..5,
          due: String.t() | nil,
          reviews: non_neg_integer(),
          due?: boolean(),
          scheduled_due?: boolean(),
          status: :new | :due | :scheduled
        }
  def card_leitner_state(doc, source, key, today \\ Date.utc_today()) do
    section = if source == :notation, do: "notation", else: "flashcards"
    today_iso = Date.to_iso8601(today)

    case get_in(doc, [section, key]) do
      nil ->
        %{box: 0, due: nil, reviews: 0, due?: true, scheduled_due?: false, status: :new}

      entry ->
        box = clamp_int(entry["box"], 1, @leitner_max_box, 1)
        due = entry["due"] || today_iso
        is_due? = due <= today_iso

        %{
          box: box,
          due: due,
          reviews: non_neg_int(entry["reviews"], 1),
          due?: is_due?,
          scheduled_due?: is_due?,
          status: if(is_due?, do: :due, else: :scheduled)
        }
    end
  end

  @doc """
  Computes overall and per-topic progress summaries across all `ready` topics
  for `ProgressLive` and `HomeLive`.
  """
  @spec summarize(doc(), [Topic.t()], Date.t()) :: map()
  def summarize(doc, topics \\ Content.topics(), today \\ Date.utc_today()) do
    code_all = Content.code_exercises()

    topic_rows =
      Enum.map(topics, fn %Topic{} = topic ->
        summarize_topic(doc, topic, code_all, today)
      end)

    total_exercises = Enum.reduce(topic_rows, 0, &(&1.exercises_total + &2))
    total_solved = Enum.reduce(topic_rows, 0, &(&1.exercises_solved + &2))
    total_attempted = Enum.reduce(topic_rows, 0, &(&1.exercises_attempted + &2))
    total_seconds = Enum.reduce(topic_rows, 0, &(&1.actual_seconds + &2))
    total_expected_seconds = Enum.reduce(topic_rows, 0, &(&1.expected_seconds_attempted + &2))

    weighted_score_sum =
      Enum.reduce(topic_rows, 0.0, fn r, acc ->
        acc + (r.avg_score || 0.0) * r.exercises_attempted
      end)

    overall_avg_score =
      if total_attempted > 0,
        do: Float.round(weighted_score_sum / total_attempted, 4),
        else: nil

    total_cards = Enum.reduce(topic_rows, 0, &(&1.cards_total + &2))
    scheduled_due = Enum.reduce(topic_rows, 0, &(&1.cards_scheduled_due + &2))
    unseen_cards = Enum.reduce(topic_rows, 0, &(&1.cards_new + &2))
    due_or_new = scheduled_due + unseen_cards

    notation_total = Enum.reduce(topic_rows, 0, &(&1.notation_total + &2))
    notation_mastered = Enum.reduce(topic_rows, 0, &(&1.notation_mastered + &2))

    code_total = length(code_all)

    code_passed =
      Enum.count(code_all, fn ce ->
        get_in(doc, ["code_lab", "#{ce.topic}/#{ce.id}", "passed"]) == true
      end)

    weak_count =
      Enum.reduce(topic_rows, 0, &(&1.weak_count + &2))

    %{
      topics: topic_rows,
      by_slug: Map.new(topic_rows, &{&1.slug, &1}),
      exercises_total: total_exercises,
      exercises_solved: total_solved,
      exercises_attempted: total_attempted,
      avg_score: overall_avg_score,
      total_seconds: total_seconds,
      expected_seconds_attempted: total_expected_seconds,
      cards_total: total_cards,
      cards_scheduled_due: scheduled_due,
      cards_new: unseen_cards,
      cards_due_today: due_or_new,
      notation_total: notation_total,
      notation_mastered: notation_mastered,
      code_total: code_total,
      code_passed: code_passed,
      weak_count: weak_count,
      exams: Map.get(doc, "exams", [])
    }
  end

  defp summarize_topic(doc, %Topic{} = topic, code_all, today) do
    ex_entries =
      Enum.map(topic.exercises, fn ex ->
        key = "#{topic.slug}/#{ex.id}"
        {ex, Map.get(doc["exercises"] || %{}, key)}
      end)

    attempted_pairs = Enum.filter(ex_entries, fn {_ex, entry} -> not is_nil(entry) end)
    exercises_total = length(topic.exercises)
    exercises_attempted = length(attempted_pairs)

    exercises_solved =
      Enum.count(attempted_pairs, fn {_ex, entry} -> clamp_score(entry["best"]) >= 0.9999 end)

    weak_static =
      Enum.count(attempted_pairs, fn {_ex, entry} -> clamp_score(entry["best"]) < 0.9999 end)

    avg_score =
      if exercises_attempted > 0 do
        sum =
          Enum.reduce(attempted_pairs, 0.0, fn {_ex, entry}, acc ->
            acc + clamp_score(entry["best"])
          end)

        Float.round(sum / exercises_attempted, 4)
      else
        nil
      end

    actual_seconds =
      Enum.reduce(attempted_pairs, 0, fn {_ex, entry}, acc ->
        acc + non_neg_int(entry["seconds"], 0)
      end)

    expected_seconds_attempted =
      Enum.reduce(attempted_pairs, 0, fn {ex, _entry}, acc ->
        acc + ex.minutes * 60
      end)

    gen_stats =
      Enum.reduce(topic.generators, {0, 0, 0}, fn gen, {att_acc, corr_acc, sec_acc} ->
        case get_in(doc, ["generated", "#{topic.slug}/#{gen.id}"]) do
          nil ->
            {att_acc, corr_acc, sec_acc}

          entry ->
            {
              att_acc + non_neg_int(entry["attempts"], 0),
              corr_acc + non_neg_int(entry["correct"], 0),
              sec_acc + non_neg_int(entry["seconds"], 0)
            }
        end
      end)

    {gen_attempts, gen_correct, gen_seconds} = gen_stats

    notation_states =
      Enum.map(topic.notation, fn ni ->
        card_leitner_state(doc, :notation, "#{topic.slug}/#{ni.id}", today)
      end)

    fc_states =
      Enum.map(topic.flashcards, fn fc ->
        card_leitner_state(doc, :concept, "#{topic.slug}/#{fc.id}", today)
      end)

    all_card_states = notation_states ++ fc_states

    notation_total = length(notation_states)
    # Box >= 3 indicates multi-day retention; weight boxes 0..5 into a 0..1 mastery ratio
    notation_mastered = Enum.count(notation_states, &(&1.box >= 3))

    notation_mastery_pct =
      if notation_total > 0 do
        box_sum = Enum.reduce(notation_states, 0, &(min(&1.box, @leitner_max_box) + &2))
        round(box_sum / (notation_total * @leitner_max_box) * 100)
      else
        0
      end

    box_counts =
      Enum.reduce(notation_states, %{0 => 0, 1 => 0, 2 => 0, 3 => 0, 4 => 0, 5 => 0}, fn st,
                                                                                         acc ->
        Map.update!(acc, st.box, &(&1 + 1))
      end)

    topic_code = Enum.filter(code_all, &(&1.topic == topic.slug))

    code_passed =
      Enum.count(topic_code, fn ce ->
        get_in(doc, ["code_lab", "#{topic.slug}/#{ce.id}", "passed"]) == true
      end)

    %{
      slug: topic.slug,
      order: topic.order,
      title: topic.title,
      exercises_total: exercises_total,
      exercises_attempted: exercises_attempted,
      exercises_solved: exercises_solved,
      weak_count: weak_static,
      avg_score: avg_score,
      actual_seconds: actual_seconds,
      expected_seconds_attempted: expected_seconds_attempted,
      gen_attempts: gen_attempts,
      gen_correct: gen_correct,
      gen_seconds: gen_seconds,
      notation_total: notation_total,
      notation_mastered: notation_mastered,
      notation_mastery_pct: notation_mastery_pct,
      notation_boxes: box_counts,
      cards_total: length(all_card_states),
      cards_scheduled_due: Enum.count(all_card_states, & &1.scheduled_due?),
      cards_new: Enum.count(all_card_states, &(&1.status == :new)),
      cards_due_today: Enum.count(all_card_states, & &1.due?),
      code_total: length(topic_code),
      code_passed: code_passed
    }
  end

  @doc """
  Resolves `doc["last_visited"]` against loaded `NetLab.Content` topics, exercises,
  and generators, returning `nil` if unset/stale or `%{path: ..., kind: ..., topic_title: ..., item_title: ...}`.
  """
  @spec resolve_last_visited(doc(), String.t()) :: map() | nil
  def resolve_last_visited(doc, locale \\ "en") when is_map(doc) do
    case Map.get(doc, "last_visited") do
      path when is_binary(path) ->
        parsed = URI.parse(path)
        segments = String.split(parsed.path || "", "/", trim: true)
        full_href = append_lang(path, locale)

        case segments do
          ["topics", slug, "practice", "gen", gen_id] ->
            with {:ok, topic} <- Content.topic(slug),
                 {:ok, gen} <- Content.generator(slug, gen_id) do
              %{
                href: full_href,
                kind: :generated,
                topic_title: topic.title,
                item_title: gen.title
              }
            else
              _ -> nil
            end

          ["topics", slug, "practice", ex_id] ->
            with {:ok, topic} <- Content.topic(slug),
                 {:ok, ex} <- Content.exercise(slug, ex_id) do
              %{
                href: full_href,
                kind: :exercise,
                topic_title: topic.title,
                item_title: ex.title
              }
            else
              _ -> nil
            end

          ["topics", slug | rest] ->
            case Content.topic(slug) do
              {:ok, topic} ->
                tab = List.first(rest) || "essentials"

                %{
                  href: full_href,
                  kind: :topic,
                  tab: tab,
                  topic_title: topic.title,
                  item_title: nil
                }

              :error ->
                nil
            end

          _ ->
            nil
        end

      _ ->
        nil
    end
  end

  # ==========================================================================
  # Internal Helpers
  # ==========================================================================

  defp strip_lang_param(path_or_uri) do
    parsed = URI.parse(path_or_uri)
    base = parsed.path || "/"

    case parsed.query do
      q when is_binary(q) and q != "" ->
        rem_q =
          q
          |> URI.decode_query()
          |> Map.delete("lang")
          |> Enum.sort_by(&elem(&1, 0))
          |> URI.encode_query()

        if rem_q == "", do: base, else: "#{base}?#{rem_q}"

      _ ->
        base
    end
  end

  defp append_lang(path, locale) do
    parsed = URI.parse(path)
    base = parsed.path || "/"

    params =
      case parsed.query do
        q when is_binary(q) and q != "" -> URI.decode_query(q)
        _ -> %{}
      end
      |> Map.put("lang", locale)
      |> Enum.sort_by(&elem(&1, 0))
      |> URI.encode_query()

    "#{base}?#{params}"
  end

  defp stringify_top_keys(map) do
    Map.new(map, fn {k, v} -> {to_string(k), v} end)
  end

  defp valid_item_key?(k) when is_binary(k) do
    byte_size(k) > 0 and byte_size(k) <= 160
  end

  defp clamp_score(n) when is_number(n) do
    n |> max(0.0) |> min(1.0) |> Kernel.*(1.0) |> Float.round(4)
  end

  defp clamp_score(s) when is_binary(s) do
    case Float.parse(String.trim(s)) do
      {num, ""} -> clamp_score(num)
      _ -> 0.0
    end
  end

  defp clamp_score(_), do: 0.0

  defp non_neg_float(n, _fb) when is_number(n) and n >= 0, do: Float.round(n * 1.0, 4)

  defp non_neg_float(s, fb) when is_binary(s) do
    case Float.parse(String.trim(s)) do
      {num, ""} when num >= 0 -> Float.round(num, 4)
      _ -> fb
    end
  end

  defp non_neg_float(_, fb), do: fb

  defp non_neg_int(n, _fb) when is_integer(n) and n >= 0, do: n
  defp non_neg_int(n, _fb) when is_float(n) and n >= 0, do: trunc(n)

  defp non_neg_int(s, fb) when is_binary(s) do
    case Integer.parse(String.trim(s)) do
      {num, ""} when num >= 0 -> num
      _ -> fb
    end
  end

  defp non_neg_int(_, fb), do: fb

  defp clamp_int(val, lo, hi, fb) do
    n = non_neg_int(val, fb)
    if n < lo, do: lo, else: min(n, hi)
  end

  defp normalize_iso_date(%Date{} = d), do: Date.to_iso8601(d)

  defp normalize_iso_date(s) when is_binary(s) do
    trimmed = s |> String.trim() |> String.slice(0, 10)

    case Date.from_iso8601(trimmed) do
      {:ok, d} -> Date.to_iso8601(d)
      _ -> nil
    end
  end

  defp normalize_iso_date(_), do: nil

  defp date_iso(%Date{} = d), do: Date.to_iso8601(d)

  defp date_iso(s) when is_binary(s) do
    normalize_iso_date(s) || Date.to_iso8601(Date.utc_today())
  end

  defp date_iso(_), do: Date.to_iso8601(Date.utc_today())

  defp maybe_put_non_nil(map, _key, nil), do: map
  defp maybe_put_non_nil(map, key, val), do: Map.put(map, key, val)
end
