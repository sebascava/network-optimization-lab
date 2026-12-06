defmodule NetLab.Content.LoaderTest do
  use ExUnit.Case, async: true

  alias NetLab.Content
  alias NetLab.Content.{CodeExercise, Error, Exercise, Loader, Markdown, Topic, TopicEntry}

  describe "compile-time content loading" do
    test "loads all topics from index.yml in course order" do
      entries = Content.index()
      orders = Enum.map(entries, & &1.order)

      assert entries != []
      assert orders == Enum.sort(orders)
      assert Enum.uniq(orders) == orders
      assert Enum.all?(entries, &match?(%TopicEntry{}, &1))
      assert Enum.any?(entries, &(&1.slug == "shortest-paths" and &1.status == :ready))

      ready_slugs = for e <- entries, e.status == :ready, do: e.slug
      assert Enum.map(Content.topics(), & &1.slug) == ready_slugs
    end

    test "loads the pilot shortest-paths topic and its sub-structs" do
      topic = Content.topic!("shortest-paths")
      assert %Topic{slug: "shortest-paths"} = topic
      assert topic in Content.topics()

      assert topic.order == 4
      assert topic.status == :ready
      assert topic.title == %{en: "Shortest paths", es: "Caminos más cortos"}
      assert topic.prerequisites == ["networks-and-trees"]

      assert length(topic.essentials) >= 5
      assert length(topic.notation) >= 8
      assert length(topic.algorithms) == 3
      assert length(topic.worked_examples) == 1
      assert length(topic.exercises) == 4
      assert length(topic.generators) == 2
      assert length(topic.flashcards) == 8
      assert length(topic.mistakes) >= 5

      assert topic.theory.en =~ "## Dijkstra's algorithm"
      assert topic.theory.es =~ "##"
      assert topic.theory_html.en =~ ~s(<h2 id="sec-1-)
      assert length(topic.theory_toc.en) == 7
      assert length(topic.theory_toc.es) == 7

      ex = Content.exercise!("shortest-paths", "ex-courier-dijkstra")
      assert %Exercise{type: :trace, level: 1, minutes: 6} = ex
      assert ex.instance.kind == :graph
      assert ex.instance.graph.directed == false
      assert length(ex.parts) == 3
    end

    test "loads the pilot Code Lab exercise" do
      code_ex = Content.code_exercise!("shortest-paths", "dijkstra-from-scratch")
      assert %CodeExercise{id: "dijkstra-from-scratch"} = code_ex
      assert code_ex in Content.code_exercises("shortest-paths")
      assert code_ex in Content.code_exercises()
      assert code_ex.level == :complete
      assert code_ex.packages == ["networkx"]
      assert code_ex.function.name == "dijkstra"
      assert code_ex.starter_code =~ "def dijkstra"
      assert code_ex.solution_code =~ "def dijkstra"
      assert code_ex.tests_code != ""

      topic_order = Map.new(Content.index(), &{&1.slug, &1.order})
      all_code = Content.code_exercises()

      sort_keys =
        Enum.map(all_code, fn ex ->
          {Map.get(topic_order, ex.topic, 999_999), ex.topic, ex.order, ex.id}
        end)

      assert sort_keys == Enum.sort(sort_keys)
    end

    test "t/2 and t_with_fallback/2 resolve localised strings and English fallback" do
      complete = %{en: "Shortest paths", es: "Caminos más cortos"}
      missing_es = %{en: "Shortest paths", es: nil}

      assert Content.t(complete, "en") == "Shortest paths"
      assert Content.t(complete, "es") == "Caminos más cortos"
      assert Content.t_with_fallback(complete, "es") == {"Caminos más cortos", false}

      assert Content.t(missing_es, "es") == "Shortest paths"
      assert Content.t_with_fallback(missing_es, "es") == {"Shortest paths", true}
      assert Content.t_with_fallback(missing_es, "en") == {"Shortest paths", false}
    end
  end

  describe "Markdown math protection" do
    test "leaves inline and display LaTeX untouched while converting surrounding Markdown" do
      md = """
      **Weight** of $W = (v_1, \\dots, v_p)$ with $A^*$:

      $$
      \\begin{aligned}
      L(W) &= \\sum_{i=1}^{p-1} d_{v_i v_{i+1}} \\\\
      d(i) + d_{ik} &< d(k)
      \\end{aligned}
      $$

      Inline code `$not_math$` stays literal.
      """

      html = Markdown.to_html(md)

      assert html =~ "<strong>Weight</strong>"
      assert html =~ "$W = (v_1, \\dots, v_p)$"
      assert html =~ "$A^*$"
      assert html =~ "\\sum_{i=1}^{p-1} d_{v_i v_{i+1}}"
      assert html =~ "d(i) + d_{ik} &amp;&lt; d(k)"
      assert html =~ "<code>$not_math$</code>"
      refute html =~ "<em>1,"
    end

    test "strips raw HTML outside math and escapes angle brackets inside math" do
      md = "Safe <script>alert(1)</script> and $<script>x</script>$."
      html = Markdown.to_html(md)

      refute html =~ "<script>"
      assert html =~ "$&lt;script&gt;x&lt;/script&gt;$"
    end
  end

  describe "Loader validation errors" do
    @tag :tmp_dir
    test "raises NetLab.Content.Error naming file and field on invalid status", %{tmp_dir: tmp} do
      content_dir = Path.join(tmp, "content")
      topics_dir = Path.join(content_dir, "topics")
      File.mkdir_p!(topics_dir)

      File.write!(
        Path.join(topics_dir, "index.yml"),
        """
        topics:
          - slug: bad-topic
            order: 1
            status: invalid_status
            title: { en: Bad topic, es: Tema malo }
        """
      )

      err =
        assert_raise Error, fn ->
          Loader.load_dir!(content_dir)
        end

      assert err.file == "content/topics/index.yml"
      assert err.field == "topics[0].status"
      assert Exception.message(err) =~ "content/topics/index.yml"
      assert Exception.message(err) =~ "topics[0].status"
    end

    @tag :tmp_dir
    test "raises NetLab.Content.Error naming file and field on unbalanced LaTeX delimiters", %{
      tmp_dir: tmp
    } do
      content_dir = Path.join(tmp, "content")
      topic_folder = Path.join([content_dir, "topics", "01-test-topic"])
      File.mkdir_p!(topic_folder)

      File.write!(
        Path.join([content_dir, "topics", "index.yml"]),
        """
        topics:
          - slug: test-topic
            order: 1
            status: ready
            title: { en: Test topic, es: Tema de prueba }
        """
      )

      File.write!(Path.join(topic_folder, "theory.en.md"), "## Intro\n\nValid $x = 1$.\n")
      File.write!(Path.join(topic_folder, "theory.es.md"), "## Intro\n\nVálido $x = 1$.\n")

      File.write!(
        Path.join(topic_folder, "topic.yml"),
        """
        slug: test-topic
        order: 1
        status: ready
        title: { en: Test topic, es: Tema de prueba }
        summary: { en: "Unclosed formula $d(i)", es: "Resumen válido" }
        essentials:
          - { en: "Point", es: "Punto" }
        """
      )

      err =
        assert_raise Error, fn ->
          Loader.load_dir!(content_dir)
        end

      assert err.file == "content/topics/01-test-topic/topic.yml"
      assert err.field == "summary.en"
      assert err.reason =~ "unbalanced $"
    end

    @tag :tmp_dir
    test "raises NetLab.Content.Error when Code Lab starter.py omits declared function", %{
      tmp_dir: tmp
    } do
      content_dir = Path.join(tmp, "content")
      topics_dir = Path.join(content_dir, "topics")
      code_folder = Path.join([content_dir, "code", "01-test-topic", "my-ex"])
      File.mkdir_p!(topics_dir)
      File.mkdir_p!(code_folder)

      File.write!(
        Path.join(topics_dir, "index.yml"),
        """
        topics:
          - slug: test-topic
            order: 1
            status: coming_soon
            title: { en: Test topic, es: Tema de prueba }
        """
      )

      File.write!(
        Path.join(code_folder, "exercise.yml"),
        """
        id: my-ex
        topic: test-topic
        order: 1
        level: use
        minutes: 10
        title: { en: Ex, es: Ej }
        goal: { en: Goal, es: Meta }
        packages: []
        worked_example:
          explanation: { en: Expl, es: Expl }
          code: "print(1)"
        task: { en: Task, es: Tarea }
        function:
          name: solve_model
          signature: "solve_model(x)"
        """
      )

      File.write!(Path.join(code_folder, "starter.py"), "def wrong_name(x):\n    pass\n")
      File.write!(Path.join(code_folder, "solution.py"), "def solve_model(x):\n    return x\n")
      File.write!(Path.join(code_folder, "tests.py"), "def test_ok():\n    assert True\n")

      err =
        assert_raise Error, fn ->
          Loader.load_dir!(content_dir)
        end

      assert err.file == "content/code/01-test-topic/my-ex/starter.py"
      assert err.field == "function.name"
      assert err.reason =~ "solve_model"
    end
  end

  describe "dev live_reload configuration" do
    test "watches lib/net_lab_web and content/ after merging config/runtime.exs" do
      compile_cfg = Config.Reader.read!("config/config.exs", env: :dev)
      runtime_cfg = Config.Reader.read!("config/runtime.exs", env: :dev)
      merged = Config.Reader.merge(compile_cfg, runtime_cfg)

      patterns =
        merged
        |> Keyword.fetch!(:network_optimization_lab)
        |> Keyword.fetch!(NetLabWeb.Endpoint)
        |> Keyword.fetch!(:live_reload)
        |> Keyword.fetch!(:patterns)

      assert Enum.any?(patterns, &Regex.match?(&1, "lib/net_lab_web/live/home_live.ex"))
      assert Enum.any?(patterns, &Regex.match?(&1, "content/topics/04-shortest-paths/topic.yml"))
      assert Enum.any?(patterns, &Regex.match?(&1, "content/code/04-shortest-paths/ex/tests.py"))
    end
  end
end
