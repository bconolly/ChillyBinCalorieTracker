"""The rules of scripts/build-food-table.py, on made-up rows. No source file is needed."""

import importlib.util
import pathlib
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
SCRIPT = pathlib.Path(__file__).parents[1] / "build-food-table.py"
spec = importlib.util.spec_from_file_location("table", SCRIPT)
table = importlib.util.module_from_spec(spec)
spec.loader.exec_module(table)


def measure(first="slice", second="", third="", grams="27", volume="0", brand=""):
    return {"Quantity": "1", "Descriptor 1": first, "Descriptor 2": second, "Descriptor 3": third,
            "Descriptor 4": brand, "Gram amount": grams, "Volume": volume}


class Names(unittest.TestCase):
    def test_drops_what_says_nothing_and_brackets(self):
        given = ["Cake, not further defined", "Oil, not further specified",
                 "Bread, white, commercial, toasted", "Beer (5% v/v)", "Iced coffee, commercially packaged "]
        self.assertEqual(table.names(given), [
            "Cake", "Oil", "Bread, white, toasted", "Beer", "Iced coffee, commercially packaged"])

    def test_keeps_the_full_name_where_two_would_be_the_same(self):
        given = ["Milk (Milo)", "Milk (Nesquik)", "Pie", "pie, commercial", "Tea"]
        self.assertEqual(table.names(given), given)

    def test_a_short_name_never_takes_another_full_name(self):
        given = ["Pie (a)", "Pie (b)", "Pie (a), commercial"]
        self.assertEqual(len({name.lower() for name in table.names(given)}), 3)


class Serves(unittest.TestCase):
    def test_labels_and_tenths_of_a_gram(self):
        rows = [measure("density ", grams="1.0089"), measure(second="regular"),
                measure("can", grams="378.37499999999994", volume="375"),
                measure("millilitres", "500", grams="525", volume="500"),
                measure("cup", "medium\n", brand="Some brand", grams="0.25")]
        self.assertEqual(table.serves(rows), [
            ["1 slice, regular", 270], ["1 cup, medium", 3], ["1 can (375 mL)", 3784],
            ["500 mL", 5250]])

    def test_usual_serve_comes_first_and_pairs_are_not_repeated(self):
        rows = [measure(second="thick", grams="38"), measure(second="regular/large", grams="40"),
                measure(third="medium", grams="30"), measure(second="thick", grams="38.02"),
                measure(grams="0.01")]
        self.assertEqual(table.serves(rows), [
            ["1 slice, medium", 300], ["1 slice, thick", 380], ["1 slice, regular/large", 400]])

    def test_drops_words_that_say_nothing_about_a_serve(self):
        rows = [measure(second="Not further defined", grams="117"),
                measure(second="woolworths", grams="154"),
                measure(second="round", third="9 cm diametre, 1 cm thickness", grams="56")]
        self.assertEqual(table.serves(rows), [
            ["1 slice", 1170], ["1 slice", 1540],
            ["1 slice, round, 9 cm diameter, 1 cm thickness", 560]])

    def test_a_drink_without_serves_gets_a_cup_from_its_density(self):
        per_ml = measure("density ", grams="1.03", volume="1")
        self.assertEqual(table.serves([per_ml], drink=True),
                         [["1 cup (250 mL)", 2575], ["100 g", 1000]])
        described = measure("density", "sliced", grams="0.5", volume="1")
        self.assertEqual(table.serves([described, per_ml], drink=True)[0][1], 2575)

    def test_no_cup_where_it_cannot_be_trusted(self):
        per_ml = measure("density", grams="1.03", volume="1")
        for rows in ([measure("density", grams="0.62", volume="0")], [per_ml, per_ml],
                     [measure("density", "sliced", grams="0.5", volume="1")]):
            self.assertEqual(table.serves(rows, drink=True), [["100 g", 1000]])
        self.assertEqual(table.serves([per_ml]), [["100 g", 1000]])
        self.assertEqual(table.serves([per_ml, measure("can")], drink=True), [["1 can", 270]])

    def test_no_cup_of_what_has_to_be_made_up_first(self):
        for name in ["Coffee, instant, dry powder", "Cocoa powder", "Tea, black, dry",
                     "Cordial base, fruit juice/flavours", "Juice concentrate, grape",
                     "Coffee & milk concentrate", "Chai latte mix, with milk solids & sugar",
                     "Beverage base, malted milk powder"]:
            self.assertFalse(table.takes_a_cup("11100001", name), name)

    def test_a_cup_of_what_is_ready_to_drink(self):
        for name in ["Tea, black", "Coffee, black, from instant coffee powder",
                     "Coffee, made from coffee & milk concentrate & water",
                     "Chai latte, made with chai mix powder & water",
                     "Vegetable &/or fruit drink, made from powder & water",
                     "Coffee, latte, single shot & legume based milk (soy)",
                     "Juice, green"]:
            self.assertTrue(table.takes_a_cup("11100001", name), name)

    def test_only_the_drinks_group_gets_a_cup(self):
        measures = {key: [measure("density", grams="1", volume="1")]
                    for key in ("11100001", "12100001")}
        text, _ = table.build([("11100001", "F1", "Tea", "4"), ("12100001", "F2", "Oats", "4")],
                              measures)
        self.assertEqual(text.count("1 cup (250 mL)"), 1)
        self.assertLess(text.index("1 cup (250 mL)"), text.index("Oats"))

    def test_a_food_without_serves_gets_100_g(self):
        self.assertEqual(table.serves([measure("density")]), [["100 g", 1000]])


class Output(unittest.TestCase):
    def test_one_line_for_each_major_group_in_id_order(self):
        foods = [("22100001", "F2", "Cream", "10"), ("11200002", "F3", "Tea", "3700"),
                 ("11100001", "F1", "Water", "0"), ("31100001", "F4", "Ghee", "3701")]
        text, left_out = table.build(foods, {})
        self.assertEqual(left_out, ["Ghee"])
        self.assertEqual(text, '[\n[["F1","Water",0,[["100 g",1000]]],'
                         '["F3","Tea",3700,[["100 g",1000]]]],\n'
                         '[["F2","Cream",10,[["100 g",1000]]]]\n]\n')

    def test_a_repeated_key_is_refused(self):
        with self.assertRaises(SystemExit):
            table.build([("11100001", "F1", "A", "1"), ("11100002", "F1", "B", "1")], {})


class Command(unittest.TestCase):
    def test_refuses_a_file_that_is_not_the_pinned_one(self):
        with tempfile.NamedTemporaryFile(suffix=".xlsx") as other:
            run = subprocess.run([sys.executable, "-I", SCRIPT, other.name, other.name, "--check"],
                                 capture_output=True, text=True)
        self.assertNotEqual(run.returncode, 0)
        self.assertIn("SHA-256", run.stderr)


if __name__ == "__main__":
    unittest.main()
