import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../widgets/village_tab_header.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/circle_service.dart';
import '../widgets/planner_viewport.dart';
import '../widgets/planner_month_calendar.dart';
import '../widgets/planner_art.dart';
import '../widgets/growth_reference_art.dart';

class _MealRecipe {
  const _MealRecipe({required this.title, required this.description,
    required this.tags, required this.prepTime,
    required this.imageUrl, required this.ingredients, required this.steps,
    required this.tip, required this.servedWith, required this.emoji,
    required this.tint, this.sourceUrl, this.imageCreditUrl});

  final String title, description, prepTime, imageUrl, tip, servedWith, emoji;
  final List<String> tags, ingredients, steps;
  final Color tint;
  final String? sourceUrl, imageCreditUrl;
}

const _mealRecipes = <_MealRecipe>[
  _MealRecipe(title: 'Crispy Chicken Caesar Wraps',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '35 min',
    imageUrl: 'assets/images/meal_photo_v2_01.jpg',
    imageCreditUrl: 'https://delivery.publix.com/store/publix/recipes/4133689-crispy-panko-parmesan-chicken-caesar-wrap-2',
    ingredients: ['1 lb chicken breast, cut into strips', '½ cup flour', '1 egg, beaten', '¾ cup panko', '4 large tortillas', '2 cups chopped romaine', '⅓ cup Caesar dressing', '¼ cup grated Parmesan', 'Salt and pepper'],
    steps: ['Heat oven to 425°F. Season chicken, then coat in flour, egg and panko.', 'Bake on an oiled rack for 18–22 minutes, turning once, until chicken reaches 165°F.', 'Toss romaine with dressing and Parmesan. Fill tortillas with chicken and salad, then roll tightly.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Fruit or roasted potatoes', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://www.pinterest.com/Askthevillage/meal-plans/'),
  _MealRecipe(title: 'Crockpot Chuck Roast',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes'], prepTime: '8 hr',
    imageUrl: 'assets/images/meal_photo_v2_02.jpg',
    imageCreditUrl: 'https://delivery.publix.com/store/publix/recipes/3767375-melt-in-your-mouth-slow-cooker-chuck-roast-with-garden-vegetables',
    ingredients: ['3 lb beef chuck roast', '1 lb baby potatoes', '3 carrots, chopped', '1 onion, sliced', '1 cup beef broth', '1 packet ranch seasoning', '1 packet au jus seasoning', '4 tbsp butter'],
    steps: ['Place potatoes, carrots and onion in the slow cooker. Set roast on top.', 'Sprinkle seasonings over the roast, add broth and dot with butter.', 'Cook on low for 8–9 hours until fork-tender. Shred or slice and serve with the cooking juices.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Green beans', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://lemonsandzest.com/perfect-pot-roast-slow-cooker/'),
  _MealRecipe(title: 'Street Corn Chicken Rice Bowls',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '35 min',
    imageUrl: 'assets/images/meal_photo_v2_03.jpg',
    imageCreditUrl: 'https://tasteofcook.com/recipes/mexican-chicken-rice-bowls',
    ingredients: ['1 lb chicken breast', '1 cup dry rice', '2 cups corn', '½ cup plain Greek yogurt', '1 lime', '¼ cup crumbled cotija', '½ tsp chili powder', '1 tbsp oil', 'Cilantro'],
    steps: ['Cook rice according to package directions.', 'Season chicken with chili powder and salt. Sauté in oil until it reaches 165°F, then slice.', 'Char corn in a hot skillet. Mix with yogurt, lime juice, cotija and cilantro.', 'Build bowls with rice, chicken and corn topping.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Avocado', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://www.thecookierookie.com/street-corn-chicken-rice-bowls/'),
  _MealRecipe(title: 'Creamy Garlic Chicken',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '35 min',
    imageUrl: 'assets/images/meal_photo_v2_04.jpg',
    imageCreditUrl: 'https://www.thecookingrecipes.com/creamy-garlic-chicken/',
    ingredients: ['1 lb chicken breasts', '½ cup flour', '2 tbsp butter', '4 garlic cloves, minced', '1 cup chicken broth', '½ cup heavy cream', '½ tsp Italian seasoning', 'Salt and pepper'],
    steps: ['Season chicken and lightly coat in flour. Sear in butter until browned on both sides.', 'Add garlic and cook briefly. Pour in broth and stir to loosen browned bits.', 'Add cream and seasoning. Simmer until chicken reaches 165°F and sauce thickens.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Mashed potatoes and green beans', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://thecozycook.com/creamy-garlic-chicken/'),
  _MealRecipe(title: 'Teriyaki Shrimp Rice Bowls',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_05.jpg',
    imageCreditUrl: 'https://www.healthyfreshmeals.com/products/teriyaki-shrimp',
    ingredients: ['1 lb peeled shrimp', '2 cups cooked jasmine rice', '¼ cup teriyaki sauce', '2 garlic cloves, minced', '1 avocado', '1 tbsp oil', 'Cilantro and sesame seeds'],
    steps: ['Warm the rice and slice the avocado.', 'Heat oil in a skillet. Cook shrimp with garlic until opaque, about 2–3 minutes per side.', 'Stir in teriyaki sauce and heat briefly. Serve over rice with avocado, cilantro and sesame seeds.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Cucumber salad', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://cookswellwithothers.com/2025/09/01/teriyaki-shrimp-rice-bowls/'),
  _MealRecipe(title: 'Shrimp and Sausage Gumbo',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '1 hr 15 min',
    imageUrl: 'assets/images/meal_photo_v2_06.jpg',
    imageCreditUrl: 'https://itsonly.recipes/view/bayou-breeze-creole-gumbo',
    ingredients: ['1 lb peeled shrimp', '12 oz smoked andouille sausage, sliced', '⅓ cup oil', '⅓ cup flour', '1 onion, diced', '1 bell pepper, diced', '2 celery stalks, diced', '4 cups seafood or chicken stock', '2 tsp Cajun seasoning', 'Cooked rice'],
    steps: ['Stir oil and flour over medium-low heat until the roux turns brown, watching closely.', 'Add onion, pepper and celery. Cook until softened, then add sausage and seasoning.', 'Gradually stir in stock and simmer for 30 minutes. Add shrimp and cook until opaque.', 'Serve over hot rice.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Cornbread', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://addapinch.com/easy-shrimp-sausage-gumbo-recipe/'),
  _MealRecipe(title: 'Mac and Cheese',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes'], prepTime: '40 min',
    imageUrl: 'assets/images/meal_photo_v2_07.jpg',
    imageCreditUrl: 'https://itsonly.recipes/view/classic-mac-and-cheese',
    ingredients: ['8 oz elbow macaroni', '2 tbsp butter', '2 tbsp flour', '2 cups milk', '2 cups shredded cheddar', '½ tsp garlic powder', '½ cup breadcrumbs', 'Salt and pepper'],
    steps: ['Heat oven to 375°F. Cook pasta until just tender and drain.', 'Melt butter, stir in flour and cook for 1 minute. Gradually whisk in milk until thickened.', 'Remove from heat and stir in cheese and seasoning. Fold in pasta.', 'Transfer to a baking dish, sprinkle with breadcrumbs and bake for 15–20 minutes.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Roasted vegetables', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://www.pinterest.com/Askthevillage/meal-plans/'),
  _MealRecipe(title: 'Beef and Broccoli',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '30 min',
    imageUrl: 'assets/images/meal_photo_v2_08.jpg',
    imageCreditUrl: 'https://www.pinterest.com/pin/beef-and-broccoli-recipe-sizzling-restaurantstyle-stir-fry--497225615125512920/',
    ingredients: ['1 lb thinly sliced flank steak', '4 cups broccoli florets', '¼ cup low-sodium soy sauce', '½ cup beef broth', '1 tbsp cornstarch', '2 garlic cloves, minced', '1 tbsp oil', '2 cups cooked rice'],
    steps: ['Whisk soy sauce, broth, cornstarch and garlic together.', 'Heat oil in a skillet and sear beef in batches. Set aside.', 'Steam broccoli until crisp-tender. Return beef to the skillet, add sauce and simmer until thickened.', 'Serve over rice.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Steamed rice', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://recipes.heart.org/en/recipes/broccoli'),
  _MealRecipe(title: 'Parmesan Crusted Tilapia',
    description: 'Village recipe inspired by the Meal Plans board. See the reference for the original or a related recipe.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_09.jpg',
    imageCreditUrl: 'https://www.tastingtable.com/746429/parmesan-crusted-tilapia-recipe/',
    ingredients: ['4 tilapia fillets', '½ cup grated Parmesan', '⅓ cup panko', '1 tbsp olive oil', '½ tsp garlic powder', '1 lemon', 'Salt and pepper'],
    steps: ['Heat oven to 400°F. Pat fish dry and season with salt and pepper.', 'Mix Parmesan, panko, oil and garlic powder. Press onto the tops of the fillets.', 'Bake for 12–15 minutes, until fish reaches 145°F. Serve with lemon wedges.'],
    tip: 'Adjust seasoning to taste and check cooking temperatures.',
    servedWith: 'Rice and roasted asparagus', emoji: '🍽️', tint: Color(0xFFF4E5D8),
    sourceUrl: 'https://www.thecookierookie.com/tilapia/'),
  _MealRecipe(title: 'Spicy Sweet and Sour Asian Meatballs',
    description: 'Baked beef meatballs glazed with plum sauce, sweet chili and sriracha. Adapted from Basil (Ashley), via Lisa’s Dinnertime Dish.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '40 min',
    imageUrl: 'assets/images/meal_photo_v2_10.jpg',
    imageCreditUrl: 'https://www.daughterjean.com/recipes/2019/3/10/sweet-and-spicy-meatballs-asian-inspired-flavor',
    ingredients: ['1 lb ground beef', '1 tsp grated ginger, divided', '⅓ cup sliced green onions', '3 tbsp soy sauce', '2 garlic cloves, minced', '½ cup panko breadcrumbs', '¾ cup plum sauce', '¼ cup sweet chili sauce', '1½ tbsp sriracha'],
    steps: ['Heat the oven to 400°F.', 'Mix beef with half the ginger, green onions, soy sauce, garlic and panko. Shape into meatballs and place on a lined baking sheet.', 'Bake for 15 minutes. Stir together plum sauce, sweet chili sauce, sriracha and the remaining ginger.', 'Coat the meatballs with sauce and bake for another 15 minutes, until the centers reach 160°F.'],
    tip: 'Adjust the sriracha to taste. Source: https://basil-albi.blogspot.com/2012/10/spicy-sweet-and-sour-asian-meatballs.html',
    servedWith: 'Steamed rice and broccoli', emoji: '🍲', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Peanut Tofu Bowls',
    description: 'Crispy tofu and colorful vegetables with a creamy peanut-lime sauce.',
    tags: ['Vegan', 'High Protein'], prepTime: '30 min',
    imageUrl: 'assets/images/meal_photo_v2_11.jpg',
    imageCreditUrl: 'https://islicravings.com/recipes/peanut-tofu-power-bowl',
    ingredients: ['14 oz extra-firm tofu', '1 cup brown rice', '1 cucumber, sliced', '1 cup shredded carrots', '2 tbsp peanut butter', '1 tbsp soy sauce', '1 lime'],
    steps: ['Cook rice according to the package directions.', 'Press and cube the tofu. Bake at 425°F for 25 minutes, turning once.', 'Whisk peanut butter, soy sauce, lime juice, and a splash of warm water.', 'Serve tofu and vegetables over rice with peanut sauce.'],
    tip: 'Pat the tofu very dry before baking so the edges crisp.',
    servedWith: 'Steamed edamame or a side of greens', emoji: '🥗', tint: Color(0xFFE9F0DF)),
  _MealRecipe(title: 'Lentil Bolognese',
    description: 'A cozy tomato and lentil sauce tossed with pasta for an easy plant-based dinner.',
    tags: ['Vegan', 'High Protein'], prepTime: '40 min',
    imageUrl: 'assets/images/meal_photo_v2_12.jpg',
    imageCreditUrl: 'https://itsonly.recipes/view/smoky-lentil-bolognese',
    ingredients: ['8 oz pasta', '1 cup brown or green lentils', '1 small onion, diced', '2 garlic cloves, minced', '1 can crushed tomatoes', '2 cups vegetable broth', '1 tsp Italian seasoning'],
    steps: ['Cook pasta until tender; reserve a little pasta water.', 'Soften onion and garlic in a pot with a drizzle of oil.', 'Add lentils, tomatoes, broth, and seasoning. Simmer until lentils are tender, about 25 minutes.', 'Spoon sauce over pasta and loosen with pasta water if needed.'],
    tip: 'Use canned lentils to make this dinner faster; rinse and add them near the end.',
    servedWith: 'Green salad or roasted vegetables', emoji: '🍝', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Chickpea Coconut Curry',
    description: 'Chickpeas simmered in a warmly spiced tomato-coconut sauce.',
    tags: ['Vegan'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_13.jpg',
    imageCreditUrl: 'https://delicesdujour.com/recipes/curry-pois-chiches-lait-coco',
    ingredients: ['2 cans chickpeas, drained', '1 can light coconut milk', '1 can diced tomatoes', '1 small onion, diced', '2 tsp curry powder', '2 cups baby spinach', '1 cup rice'],
    steps: ['Start the rice according to the package directions.', 'Cook onion with curry powder until fragrant.', 'Add chickpeas, coconut milk, and tomatoes. Simmer for 15 minutes.', 'Stir in spinach until wilted and serve over rice.'],
    tip: 'Add a squeeze of lemon at the end to brighten the curry.',
    servedWith: 'Rice, warm flatbread, or cucumber salad', emoji: '🍛', tint: Color(0xFFF3EBD8)),
  _MealRecipe(title: 'Greek Chicken Bowls',
    description: 'Seasoned chicken, crisp vegetables, rice, and a simple yogurt sauce.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '30 min',
    imageUrl: 'assets/images/meal_photo_v2_14.jpg',
    imageCreditUrl: 'https://www.therandomrecipe.com/recipes/food/greek-chicken-rice-bowls-with-tzatziki',
    ingredients: ['1 lb boneless chicken breast', '1 cup rice', '1 cucumber, chopped', '1 cup cherry tomatoes', '½ cup plain Greek yogurt', '1 lemon', '1 tsp oregano'],
    steps: ['Cook rice according to the package directions.', 'Season chicken with oregano, lemon, salt, and pepper; cook until the center reaches 165°F.', 'Stir yogurt with lemon juice and a spoonful of water.', 'Slice chicken and serve over rice with vegetables and yogurt sauce.'],
    tip: 'Let the chicken rest for 5 minutes before slicing to keep it juicy.',
    servedWith: 'Hummus, olives, or warm pita', emoji: '🍗', tint: Color(0xFFE9F0DF)),
  _MealRecipe(title: 'Salmon Rice Bowls',
    description: 'Flaky salmon with rice, crunchy vegetables, and a quick savory dressing.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_15.jpg',
    imageCreditUrl: 'https://www.punchfork.com/recipe/Salmon-Bowls-Tastes-Better-from-Scratch',
    ingredients: ['2 salmon fillets', '1 cup rice', '1 cucumber, sliced', '1 avocado, sliced', '1 tbsp soy sauce', '1 tsp honey', '1 tsp sesame seeds'],
    steps: ['Cook rice according to the package directions.', 'Bake salmon at 400°F for 12–15 minutes, until it flakes easily.', 'Mix soy sauce and honey for a quick dressing.', 'Serve salmon over rice with cucumber and avocado; drizzle with dressing.'],
    tip: 'For food safety, cook fish until it reaches 145°F at its thickest point.',
    servedWith: 'Steamed broccoli or edamame', emoji: '🐟', tint: Color(0xFFE6EFF0)),
  _MealRecipe(title: 'Turkey Taco Skillet',
    description: 'A one-pan family dinner with lean turkey, beans, corn, and warm spices.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_16.jpg',
    imageCreditUrl: 'https://recipesbyleah.com/recipes/quick-ground-turkey-taco-skillet-dinner',
    ingredients: ['1 lb ground turkey', '1 can black beans, drained', '1 cup corn', '1 can diced tomatoes', '1 tbsp taco seasoning', '1 cup shredded cheese (optional)', 'Tortillas or rice'],
    steps: ['Cook turkey in a skillet until no longer pink, breaking it into small pieces.', 'Stir in taco seasoning, beans, corn, and tomatoes.', 'Simmer for 8–10 minutes until hot and slightly thickened.', 'Serve with tortillas or rice and add cheese if you like.'],
    tip: 'Ground turkey should reach 165°F. Add a splash of broth if the skillet gets too dry.',
    servedWith: 'Avocado, salsa, and shredded lettuce', emoji: '🌮', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Sheet-Pan Chicken & Vegetables',
    description: 'A simple oven dinner with seasoned chicken, potatoes, and vegetables.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '40 min',
    imageUrl: 'assets/images/meal_photo_v2_17.jpg',
    imageCreditUrl: 'https://www.cookingclassy.com/sheet-pan-roasted-chicken-with-root-vegetables/',
    ingredients: ['1 lb chicken thighs', '12 oz baby potatoes, halved', '1 bell pepper, chopped', '1 red onion, wedged', '1 tbsp olive oil', '1 tsp garlic powder', '1 tsp paprika'],
    steps: ['Heat oven to 425°F and line a sheet pan.', 'Toss potatoes and vegetables with oil and seasonings.', 'Add chicken and spread everything in one layer.', 'Roast until vegetables are tender and chicken reaches 165°F, about 25–30 minutes.'],
    tip: 'Cut the potatoes evenly so they cook at the same pace.',
    servedWith: 'Lemon wedges and a green salad', emoji: '🍽️', tint: Color(0xFFF3EBD8)),
  _MealRecipe(title: 'Creamy Tomato Pasta',
    description: 'A weeknight pasta with tomato, spinach, and a little cream.',
    tags: ['Regular Recipes'], prepTime: '25 min',
    imageUrl: 'assets/images/meal_photo_v2_18.jpg',
    imageCreditUrl: 'https://cookwithlucia.com/recipes/one-pot-pasta-alla-vodka',
    ingredients: ['8 oz pasta', '1 tbsp olive oil', '2 garlic cloves, minced', '1 can crushed tomatoes', '½ cup cream or unsweetened oat cream', '2 cups baby spinach', '¼ cup grated parmesan (optional)'],
    steps: ['Cook pasta until tender; reserve ½ cup pasta water.', 'Warm oil and garlic in a pan, then add tomatoes and simmer for 10 minutes.', 'Stir in cream and spinach until the spinach wilts.', 'Toss with pasta, adding pasta water as needed. Finish with parmesan.'],
    tip: 'For a vegan version, use oat cream and skip the parmesan or use a dairy-free alternative.',
    servedWith: 'Garlic bread or a simple green salad', emoji: '🍝', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Jerk Chickpea Bowls',
    description: 'Spiced chickpeas with rice, sweet mango, and crunchy cabbage.',
    tags: ['Vegan', 'High Protein'], prepTime: '30 min', imageUrl: 'assets/images/meal_photo_v2_19.jpg',
    imageCreditUrl: 'https://www.myfoodbag.co.nz/recipes/details/36230-Jamaican-Jerk-Power-Bowl-with-Quinoa--Smashed-Avo',
    ingredients: ['2 cans chickpeas, drained', '1 cup rice', '2 tsp jerk seasoning', '1 mango, diced', '2 cups shredded cabbage', '1 lime', '1 tbsp olive oil'],
    steps: ['Cook rice according to the package directions.', 'Pat chickpeas dry and toss with oil and jerk seasoning.', 'Cook chickpeas in a skillet for 8–10 minutes until warmed through and lightly crisp.', 'Serve over rice with mango, cabbage, and lime juice.'],
    tip: 'Check the heat level of the jerk seasoning before adding more.',
    servedWith: 'Avocado or sliced cucumber', emoji: '🥭', tint: Color(0xFFF3EBD8)),
  _MealRecipe(title: 'Black Bean Sweet Potato Tacos',
    description: 'Roasted sweet potatoes and black beans in warm tortillas.',
    tags: ['Vegan', 'High Protein'], prepTime: '35 min', imageUrl: 'assets/images/meal_photo_v2_20.jpg',
    imageCreditUrl: 'https://gustavskitchen.se/recept/rostade-sotpotatis-tacos-med-svarta-bonor-och-avokado-pepitadipp',
    ingredients: ['2 sweet potatoes, diced', '1 can black beans, drained', '8 small tortillas', '1 tsp cumin', '1 tbsp olive oil', '1 avocado', '1 lime'],
    steps: ['Heat oven to 425°F.', 'Toss sweet potatoes with oil and cumin; roast for 25 minutes until tender.', 'Warm beans in a saucepan and heat tortillas.', 'Fill tortillas with potatoes and beans; top with avocado and lime.'],
    tip: 'Roast extra sweet potato for another meal later in the week.',
    servedWith: 'Salsa or a cabbage slaw', emoji: '🌮', tint: Color(0xFFE9F0DF)),
  _MealRecipe(title: 'Garlic White Bean Soup',
    description: 'A comforting one-pot soup with white beans, vegetables, and spinach.',
    tags: ['Vegan', 'High Protein'], prepTime: '30 min', imageUrl: 'assets/images/meal_photo_v2_21.jpg',
    imageCreditUrl: 'https://www.knuspr.de/chef/2410-cremige-weisse-bohnensuppe-mit-rosmarin',
    ingredients: ['2 cans white beans, drained', '1 onion, diced', '2 carrots, chopped', '3 garlic cloves, minced', '4 cups vegetable broth', '2 cups baby spinach', '1 lemon'],
    steps: ['Soften onion and carrots in a pot with a little oil for 6 minutes.', 'Add garlic, beans, and broth; simmer for 15 minutes.', 'Mash some beans against the side of the pot to thicken the soup.', 'Stir in spinach and finish with lemon juice.'],
    tip: 'Rinse canned beans to keep the broth tasting fresh.',
    servedWith: 'Crusty bread', emoji: '🥣', tint: Color(0xFFE6EFF0)),
  _MealRecipe(title: 'Teriyaki Chicken Stir-Fry',
    description: 'Chicken and colorful vegetables in a quick savory sauce.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '30 min', imageUrl: 'assets/images/meal_photo_v2_22.jpg',
    imageCreditUrl: 'https://delivery.publix.com/store/publix/recipes/4134024-30-minute-ginger-garlic-teriyaki-chicken-stir-fry-with-fresh-vegetables-2',
    ingredients: ['1 lb chicken breast, sliced', '1 bell pepper, sliced', '2 cups broccoli florets', '1 carrot, sliced', '3 tbsp teriyaki sauce', '1 cup rice', '1 tbsp oil'],
    steps: ['Cook rice according to the package directions.', 'Cook chicken in oil until it reaches 165°F.', 'Add vegetables and stir-fry until tender-crisp.', 'Stir in teriyaki sauce and serve over rice.'],
    tip: 'Cut the chicken into even pieces so it cooks uniformly.',
    servedWith: 'Sesame seeds or sliced green onions', emoji: '🍚', tint: Color(0xFFE9F0DF)),
  _MealRecipe(title: 'Lemon Garlic Shrimp Pasta',
    description: 'A bright pasta with shrimp, garlic, lemon, and spinach.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '25 min', imageUrl: 'assets/images/meal_photo_v2_23.jpg',
    imageCreditUrl: 'https://itsonly.recipes/view/lemon-garlic-butter-shrimp-pasta',
    ingredients: ['1 lb peeled shrimp', '8 oz pasta', '3 garlic cloves, minced', '1 lemon', '2 cups baby spinach', '1 tbsp olive oil', '¼ cup pasta water'],
    steps: ['Cook pasta; reserve some cooking water.', 'Cook shrimp in oil with garlic until opaque, about 2–3 minutes per side.', 'Add spinach, lemon juice, and reserved pasta water.', 'Toss with pasta and serve immediately.'],
    tip: 'Remove shrimp from the heat as soon as they turn opaque.',
    servedWith: 'Green salad', emoji: '🍤', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Turkey Meatball Pitas',
    description: 'Tender turkey meatballs tucked into pita with cucumber yogurt.',
    tags: ['High Protein', 'Regular Recipes'], prepTime: '35 min', imageUrl: 'assets/images/meal_photo_v2_24.jpg',
    imageCreditUrl: 'https://www.homechef.com/meals/one-sheet-turkey-meatball-wraps-standard',
    ingredients: ['1 lb ground turkey', '1 egg', '¼ cup breadcrumbs', '1 tsp oregano', '4 pitas', '½ cup plain Greek yogurt', '1 cucumber'],
    steps: ['Heat oven to 400°F and mix turkey, egg, breadcrumbs, and oregano.', 'Shape into small meatballs and bake for 18–22 minutes until they reach 165°F.', 'Mix yogurt with chopped cucumber.', 'Serve meatballs in warm pitas with cucumber yogurt.'],
    tip: 'Wet your hands before shaping the meatballs to prevent sticking.',
    servedWith: 'Tomato salad', emoji: '🥙', tint: Color(0xFFF3EBD8)),
  _MealRecipe(title: 'Baked Ziti with Spinach',
    description: 'A hearty family pasta bake with tomato sauce and melted cheese.',
    tags: ['Regular Recipes'], prepTime: '45 min', imageUrl: 'assets/images/meal_photo_v2_25.jpg',
    imageCreditUrl: 'https://flavorfulseasons.com/baked-ziti-with-spinach-and-ricotta/',
    ingredients: ['12 oz ziti pasta', '2 cups marinara sauce', '2 cups baby spinach', '1 cup ricotta', '1 cup shredded mozzarella', '1 tsp Italian seasoning'],
    steps: ['Heat oven to 375°F and cook pasta just shy of tender.', 'Mix pasta with marinara, spinach, ricotta, and Italian seasoning.', 'Transfer to a baking dish and top with mozzarella.', 'Bake for 20–25 minutes until hot and bubbling.'],
    tip: 'Assemble ahead and refrigerate until ready to bake.',
    servedWith: 'Roasted broccoli or salad', emoji: '🍝', tint: Color(0xFFF4E5D8)),
  _MealRecipe(title: 'Chicken Fajita Wraps',
    description: 'Skillet chicken and peppers wrapped with salsa and greens.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '25 min', imageUrl: 'assets/images/meal_photo_v2_26.jpg',
    imageCreditUrl: 'https://www.marketbasketfoods.com/recipes',
    ingredients: ['1 lb chicken breast, sliced', '2 bell peppers, sliced', '1 onion, sliced', '1 tbsp fajita seasoning', '4 tortillas', '½ cup salsa', '2 cups lettuce'],
    steps: ['Cook chicken with fajita seasoning until it reaches 165°F.', 'Add peppers and onion; cook until softened.', 'Warm tortillas and fill with chicken and vegetables.', 'Top with salsa and lettuce before wrapping.'],
    tip: 'Use leftover filling over rice for lunch.',
    servedWith: 'Black beans or guacamole', emoji: '🌯', tint: Color(0xFFF3EBD8)),
  _MealRecipe(title: 'Breakfast Egg Muffins',
    description: 'Make-ahead egg cups with spinach and peppers for busy mornings.',
    tags: ['Regular Recipes', 'High Protein'], prepTime: '30 min', imageUrl: 'assets/images/meal_photo_v2_27.jpg',
    imageCreditUrl: 'https://www.snapcalorie.com/learn/foods/egg_muffins.html',
    ingredients: ['8 eggs', '1 bell pepper, diced', '1 cup baby spinach, chopped', '¼ cup milk', '½ cup shredded cheese', '1 tsp olive oil'],
    steps: ['Heat oven to 350°F and grease a 12-cup muffin tin.', 'Whisk eggs with milk; stir in pepper, spinach, and cheese.', 'Divide evenly among the muffin cups.', 'Bake for 18–22 minutes until the centers are fully set.'],
    tip: 'Cool and refrigerate in a covered container for up to 3 days.',
    servedWith: 'Fruit and toast', emoji: '🍳', tint: Color(0xFFE9F0DF)),
];

class PlanMyWeekScreen extends StatefulWidget {
  const PlanMyWeekScreen({super.key});
  @override
  State<PlanMyWeekScreen> createState() => _PlanMyWeekScreenState();
}

class _PlanMyWeekScreenState extends State<PlanMyWeekScreen> {
  static const cream = PlannerPalette.cream, sage = PlannerPalette.forest;
  static const ink = Color(0xFF172019), line = Color(0xFFDCC9A9);
  static const colors = [Color(0xFFE8EBDD), Color(0xFFF5E5E1),
    Color(0xFFF5EDD9), Color(0xFFEDE5F0), Color(0xFFE8F0EC), Color(0xFFF6E9E4)];
  late DateTime weekStart, selectedDay, _visibleMonth;
  bool _monthView = false, _monthLoading = true, _monthSaving = false;
  int _monthRequest = 0;
  String? _monthError;
  String _plannerOwner = '';
  String _monthlyIntention = '', _monthlyReview = '';
  Map<String, Map<String, dynamic>> _monthWeeks = {};
  final TextEditingController _monthDraft = TextEditingController();
  bool daySelected = false, loading = true;
  String section = 'Overview', review = '';
  String? _loadError;
  int _loadRequest = 0;
  String _recipeFilter = 'Vegan';
  Set<String> _savedRecipes = {};
  StreamSubscription<User?>? _recipeAuthSubscription;
  String? _recipeOwner;
  int _recipeLoadGeneration = 0;
  bool _recipesReady = false, _savingRecipe = false;
  final TextEditingController _taskDraft = TextEditingController();
  final TextEditingController _reviewDraft = TextEditingController();
  DateTime? _draftTaskDay;
  List<Map<String, dynamic>> goals = [], tasks = [], groceries = [];
  Map<String, dynamic> meals = {}, notes = {};
  bool shareTasks = true, shareMeals = false, shareSchedule = true;
  String? shareToken;
  final CircleService _circleService = CircleService();

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    weekStart = _monday(now);
    selectedDay = DateTime(now.year, now.month, now.day);
    daySelected = false;
    _visibleMonth = DateTime(now.year, now.month);
    _plannerOwner = _uid;
    _load();
    _loadMonth(clear: true);
    _recipeAuthSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      if ((user?.uid ?? '') != _plannerOwner) {
        _plannerOwner = user?.uid ?? '';
        setState(() {
          goals = []; tasks = []; groceries = []; meals = {}; notes = {};
          review = ''; shareToken = null; section = 'Overview';
          _monthDraft.clear(); _taskDraft.clear(); _reviewDraft.clear();
        });
        unawaited(_load());
        unawaited(_loadMonth(clear: true));
      }
      unawaited(_loadSavedRecipes(user));
    });
  }

  Future<void> _loadSavedRecipes(User? user) async {
    final generation = ++_recipeLoadGeneration;
    final owner = user?.uid;
    if (!mounted) return;
    setState(() {
      _recipeOwner = owner;
      _savedRecipes = {};
      _recipesReady = false;
      _savingRecipe = false;
    });
    if (owner == null || user!.isAnonymous) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final titles = prefs.getStringList('saved_meal_recipes_$owner') ?? <String>[];
      if (!mounted || generation != _recipeLoadGeneration) return;
      setState(() { _savedRecipes = titles.toSet(); _recipesReady = true; });
    } catch (_) {
      if (mounted && generation == _recipeLoadGeneration) {
        _msg('Could not load saved recipes. Reopen the planner to try again.');
      }
    }
  }

  Future<void> _toggleSavedRecipe(_MealRecipe recipe) async {
    final owner = _recipeOwner;
    if (owner == null || FirebaseAuth.instance.currentUser?.isAnonymous == true) {
      _msg('Sign in to save recipes.');
      return;
    }
    if (!_recipesReady || _savingRecipe || _uid != owner) return;
    final generation = _recipeLoadGeneration;
    final wasSaved = _savedRecipes.contains(recipe.title);
    final next = {..._savedRecipes};
    if (wasSaved) { next.remove(recipe.title); } else { next.add(recipe.title); }
    setState(() => _savingRecipe = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setStringList('saved_meal_recipes_$owner', next.toList());
      if (!ok) throw StateError('Recipe save failed');
      if (!mounted || generation != _recipeLoadGeneration) return;
      setState(() => _savedRecipes = next);
      _msg(wasSaved ? 'Recipe removed from Saved.' : 'Recipe saved on this device.');
    } catch (_) {
      if (mounted && generation == _recipeLoadGeneration) {
        _msg('Could not save the recipe. Please try again.');
      }
    } finally {
      if (mounted && generation == _recipeLoadGeneration) {
        setState(() => _savingRecipe = false);
      }
    }
  }

  @override
  void dispose() {
    _recipeAuthSubscription?.cancel();
    _taskDraft.dispose();
    _reviewDraft.dispose();
    _monthDraft.dispose();
    super.dispose();
  }

  DateTime _monday(DateTime d) => plannerMonday(d);
  String _key(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get _weekId => _key(weekStart);
  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore.instance
      .collection('weekly_plans').doc(_uid).collection('weeks').doc(_weekId);

  List<Map<String, dynamic>> _list(dynamic value) => value is List
      ? value.whereType<Map>().map((v) => Map<String, dynamic>.from(v)).toList()
      : <Map<String, dynamic>>[];

  Future<void> _load() async {
    final request = ++_loadRequest;
    final document = _doc;
    final owner = _uid;
    setState(() { loading = true; _loadError = null; });
    if (_uid.isEmpty) { setState(() => loading = false); return; }
    try {
      // Use an existing cached plan immediately. An absent cached document
      // is not evidence of an empty week: wait for the server in that case.
      final snapshot = await document.snapshots(includeMetadataChanges: true)
          .firstWhere((snapshot) => snapshot.exists || !snapshot.metadata.isFromCache)
          .timeout(const Duration(seconds: 12));
      final d = snapshot.data() ?? {};
      if (!mounted || request != _loadRequest || owner != _uid) return;
      setState(() {
        goals = _list(d['goals']); tasks = _list(d['tasks']);
        groceries = _list(d['groceries']);
        meals = Map<String, dynamic>.from(d['meals'] as Map? ?? {});
        notes = Map<String, dynamic>.from(d['notes'] as Map? ?? {});
        final sharing = Map<String, dynamic>.from(d['sharing'] as Map? ?? {});
        shareTasks = sharing['tasks'] is bool ? sharing['tasks'] as bool : true;
        shareMeals = sharing['meals'] is bool ? sharing['meals'] as bool : false;
        shareSchedule = sharing['schedule'] is bool ? sharing['schedule'] as bool : true;
        shareToken = sharing['token'] as String?;
        review = d['review'] as String? ?? ''; loading = false;
      });
    } catch (error) {
      if (!mounted || request != _loadRequest || owner != _uid) return;
      setState(() {
        loading = false;
        _loadError = error is TimeoutException
            ? 'Your week is taking longer to load. Check your connection and try again.'
            : 'Your week could not be loaded. Please try again.';
      });
    }
  }

  Future<bool> _save() async {
    if (_uid.isEmpty) { _msg('Sign in to save your weekly plan.'); return false; }
    try {
      await _doc.set({'goals': goals, 'tasks': tasks, 'groceries': groceries,
        'meals': meals, 'notes': notes, 'review': review,
        'sharing': {'tasks': shareTasks, 'meals': shareMeals,
          'schedule': shareSchedule, if (shareToken != null) 'token': shareToken},
        'updatedAt': FieldValue.serverTimestamp()});
      if (shareToken != null && !await _syncShareLink()) return false;
      if (mounted && _monthView) unawaited(_loadMonth());
      return true;
    } on FirebaseException catch (e) {
      _msg('Could not save your plan: ${e.message ?? e.code}');
      return false;
    }
  }

  void _msg(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<String?> _input(String title, {String hint = 'Write here', String initial = ''}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: cream,
      title: Text(title, style: GoogleFonts.playfairDisplay(color: ink)),
      content: TextField(controller: c, autofocus: true, maxLength: 180,
        decoration: InputDecoration(hintText: hint, filled: true,
          fillColor: Colors.white, border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14)))),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: sage),
          onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Save')),
      ],
    ));
  }

  Future<void> _add(List<Map<String, dynamic>> list, String title, {bool task = false}) async {
    final text = await _input(title);
    if (text == null || text.isEmpty) return;
    setState(() => list.add(task
      ? {'title': text, if (daySelected) 'day': _key(selectedDay), 'done': false}
      : {'title': text, 'done': false}));
    await _save();
  }

  void _openTaskPage() => setState(() {
    _draftTaskDay = daySelected ? selectedDay : null;
    section = 'Task List';
  });

  Future<void> _saveTaskDraft() async {
    final title = _taskDraft.text.trim();
    if (title.isEmpty) return;
    final taskDay = _draftTaskDay;
    setState(() {
      tasks.add({'title': title, if (taskDay != null) 'day': _key(taskDay), 'done': false});
      _taskDraft.clear();
      if (taskDay == null) {
        daySelected = false;
      } else {
        selectedDay = taskDay;
        daySelected = true;
      }
    });
    await _save();
  }

  Future<void> _reorderDayTasks(int oldIndex, int newIndex) async {
    final indices = <int>[
      for (var i = 0; i < tasks.length; i++)
        if (!daySelected || tasks[i]['day'] == _key(selectedDay)) i,
    ];
    if (oldIndex < newIndex) newIndex--;
    setState(() {
      final dayTasks = indices.map((i) => tasks[i]).toList();
      final moved = dayTasks.removeAt(oldIndex);
      dayTasks.insert(newIndex, moved);
      for (var i = 0; i < indices.length; i++) {
        tasks[indices[i]] = dayTasks[i];
      }
    });
    await _save();
  }

  String get _activePlanKey => daySelected ? _key(selectedDay) : 'week';
  String get _activePlanLabel => daySelected ? _weekday(selectedDay) : 'this week';

  Future<void> _meal() async {
    final key = _activePlanKey;
    final value = await _input('Plan meals for ${_activePlanLabel}',
      hint: 'Breakfast, lunch, or dinner', initial: meals[key] as String? ?? '');
    if (value == null) return;
    setState(() { if (value.isEmpty) { meals.remove(key); } else { meals[key] = value; } });
    await _save();
  }

  Future<void> _addRecipeToDay(_MealRecipe recipe) async {
    final key = _activePlanKey;
    final existing = (meals[key] as String? ?? '').trim();
    if (!existing.toLowerCase().contains(recipe.title.toLowerCase())) {
      setState(() => meals[key] = existing.isEmpty
        ? recipe.title : '$existing · ${recipe.title}');
      await _save();
    }
    if (mounted) Navigator.of(context).pop();
    _msg('${recipe.title} added to ${_activePlanLabel}.');
  }

  Future<void> _addRecipeIngredients(_MealRecipe recipe) async {
    final existing = groceries.map((item) =>
      (item['title'] as String? ?? '').trim().toLowerCase()).toSet();
    final additions = recipe.ingredients.where((ingredient) =>
      !existing.contains(ingredient.trim().toLowerCase()));
    final newItems = additions.map((ingredient) =>
      {'title': ingredient, 'done': false});
    setState(() => groceries.addAll(newItems));
    await _save();
    _msg('Ingredients added to your grocery list.');
  }

  Future<void> _showRecipe(_MealRecipe recipe) => showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: cream,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(dialogContext).height * .82),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Expanded(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _recipeImage(recipe, height: 185),
                const SizedBox(height: 14),
                Wrap(spacing: 7, runSpacing: 6, children: [
                  for (final tag in recipe.tags) _recipeTag(tag),
                  _recipeTag(recipe.prepTime, isTime: true),
                ]),
                const SizedBox(height: 8),
                Text(recipe.title, style: GoogleFonts.playfairDisplay(
                  fontSize: 25, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 4),
                Text(recipe.description, style: const TextStyle(color: ink)),
                const SizedBox(height: 18),
                _recipeSectionTitle('Ingredients'),
                const SizedBox(height: 5),
                for (final ingredient in recipe.ingredients)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(padding: EdgeInsets.only(top: 7),
                          child: Icon(Icons.circle, size: 5, color: sage)),
                        const SizedBox(width: 9),
                        Expanded(child: Text(ingredient)),
                      ])),
                const SizedBox(height: 14),
                _recipeSectionTitle('Method'),
                const SizedBox(height: 7),
                for (var i = 0; i < recipe.steps.length; i++)
                  Padding(padding: const EdgeInsets.only(bottom: 9),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(radius: 12, backgroundColor: sage,
                          child: Text('${i + 1}', style: const TextStyle(
                            color: Colors.white, fontSize: 11))),
                        const SizedBox(width: 9),
                        Expanded(child: Padding(padding: const EdgeInsets.only(top: 3),
                          child: Text(recipe.steps[i]))),
                      ])),
                const SizedBox(height: 4),
                _recipeNote(Icons.lightbulb_outline, 'Tip', recipe.tip),
                const SizedBox(height: 8),
                _recipeNote(Icons.restaurant_menu, 'Best served with', recipe.servedWith),
                if (recipe.imageCreditUrl != null)
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        if (!await launchUrl(Uri.parse(recipe.imageCreditUrl!),
                            mode: LaunchMode.externalApplication)) {
                          _msg('Could not open the photo source.');
                        }
                      } catch (_) {
                        _msg('Could not open the photo source.');
                      }
                    },
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Photo source'),
                  ),
                if (recipe.sourceUrl != null)
                  TextButton.icon(
                    onPressed: () async {
                      final uri = Uri.tryParse(recipe.sourceUrl!);
                      if (uri != null) {
                        try {
                          if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                            _msg('Could not open the recipe reference.');
                          }
                        } catch (_) {
                          _msg('Could not open the recipe reference.');
                        }
                      }
                    },
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Recipe reference'),
                  ),
              ])),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Wrap(alignment: WrapAlignment.end, spacing: 4,
              runSpacing: 4, children: [
                TextButton(onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Close')),
                TextButton.icon(onPressed: () => _addRecipeIngredients(recipe),
                  icon: const Icon(Icons.shopping_basket_outlined),
                  label: const Text('Add ingredients')),
                FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: sage),
                  onPressed: () => _addRecipeToDay(recipe),
                  icon: const Icon(Icons.add),
                  label: Text('Add to ${daySelected ? _shortDay(selectedDay) : 'week'}')),
              ])),
        ])),
      ),
    );

  Widget _recipeSectionTitle(String title) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(color: sage, borderRadius: BorderRadius.circular(5)),
    child: Text(title.toUpperCase(), style: const TextStyle(color: Colors.white,
      fontWeight: FontWeight.w700, letterSpacing: .7, fontSize: 12)));

  Widget _recipeNote(IconData icon, String title, String text) => Container(
    width: double.infinity, padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(color: Colors.white,
      border: Border.all(color: line), borderRadius: BorderRadius.circular(12)),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: sage, size: 19), const SizedBox(width: 8),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(title, style: const TextStyle(color: sage,
          fontWeight: FontWeight.w700, fontSize: 12)), Text(text)])),
    ]));

  Widget _recipeTag(String label, {bool isTime = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(color: isTime ? Colors.white : colors[0],
      borderRadius: BorderRadius.circular(20), border: Border.all(color: line)),
    child: Text(label, style: const TextStyle(fontSize: 11, color: sage,
      fontWeight: FontWeight.w600)));

  Widget _recipeImage(_MealRecipe recipe, {double height = 145, bool showSave = false}) => LayoutBuilder(
    builder: (context, constraints) {
      final logicalWidth = constraints.maxWidth.isFinite ? constraints.maxWidth : 400.0;
      final decodeWidth = (logicalWidth * MediaQuery.devicePixelRatioOf(context))
          .ceil().clamp(160, 1200).toInt();
      return ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: SizedBox(width: double.infinity,
          height: showSave && constraints.maxWidth.isFinite
              ? (constraints.maxWidth * .75).clamp(120.0, 340.0).toDouble() : height,
          child: Stack(fit: StackFit.expand, children: [
            Container(color: recipe.tint, alignment: Alignment.center,
              child: Text(recipe.emoji, style: const TextStyle(fontSize: 62))),
            if (recipe.imageUrl.startsWith('assets/'))
              Image.asset(recipe.imageUrl, fit: BoxFit.cover, cacheWidth: decodeWidth)
            else
              Image.network(recipe.imageUrl, fit: BoxFit.cover, cacheWidth: decodeWidth,
                errorBuilder: (_, __, ___) => Container(color: recipe.tint,
                  alignment: Alignment.center,
                  child: Text(recipe.emoji, style: const TextStyle(fontSize: 62)))),
            if (!showSave) Positioned(left: 10, top: 10, child: _recipeTag(recipe.prepTime, isTime: true)),
            if (showSave)
              Positioned(right: 8, top: 8, child: Material(
                color: Colors.white, shape: const CircleBorder(), elevation: 2,
                child: IconButton(
                  tooltip: _savedRecipes.contains(recipe.title) ? 'Remove saved recipe' : 'Save recipe',
                  onPressed: _savingRecipe ? null : () => _toggleSavedRecipe(recipe),
                  icon: Icon(_savedRecipes.contains(recipe.title) ? Icons.bookmark : Icons.bookmark_border,
                    color: sage),
                ))),
          ])));
    });

  Future<void> _note() async {
    final key = _key(selectedDay);
    final value = await _input('Note for ${_weekday(selectedDay)}',
      hint: 'A reminder or thought', initial: notes[key] as String? ?? '');
    if (value == null) return;
    setState(() { if (value.isEmpty) { notes.remove(key); } else { notes[key] = value; } });
    await _save();
  }

  void _openReviewEditor() {
    _reviewDraft.text = review;
    setState(() => section = 'Weekly Reflection');
  }

  Future<void> _saveReview() async {
    final previousReview = review;
    setState(() => review = _reviewDraft.text.trim());
    if (await _save()) {
      if (!mounted) return;
      setState(() => section = 'Weekly Review');
      _msg('Weekly reflection saved.');
    } else if (mounted) {
      setState(() => review = previousReview);
    }
  }

  Widget _weeklyReflectionEditor() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Your weekly reflection',
        style: GoogleFonts.playfairDisplay(fontSize: 24,
          color: ink, fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      const Text('Celebrate what went well and consider what you want to carry into next week.',
        style: TextStyle(color: sage)),
      const SizedBox(height: 16),
      Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: line),
          borderRadius: BorderRadius.circular(18),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: TextField(
          controller: _reviewDraft,
          autofocus: true,
          maxLength: 10000,
          minLines: 10,
          maxLines: null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'What went well? What would you like to change?',
            border: InputBorder.none,
            alignLabelWithHint: true,
          ),
        ),
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => setState(() => section = 'Weekly Review'),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: sage),
            onPressed: _saveReview,
            icon: const Icon(Icons.save_outlined),
            label: const Text('Save reflection'),
          ),
        ],
      ),
    ],
  );

  Future<void> _toggle(List<Map<String, dynamic>> list, int i) async {
    setState(() => list[i]['done'] = list[i]['done'] != true);
    await _save();
  }
  Future<void> _remove(List<Map<String, dynamic>> list, int i) async {
    setState(() => list.removeAt(i)); await _save();
  }
  void _moveWeek(int n) {
    setState(() {
      weekStart = plannerAddDays(weekStart, n * 7);
      selectedDay = weekStart;
      daySelected = false;
      _draftTaskDay = null;
      section = 'Overview';
      _visibleMonth = DateTime(selectedDay.year, selectedDay.month);
      if (_monthView) daySelected = true;
    });
    _load();
    if (_monthView) _loadMonth(clear: true);
  }

  // Monthly records live in the existing owner-only weekly_plans namespace
  // with a reserved, non-date ID. They never enter the weekly share payload.
  DocumentReference<Map<String, dynamic>> _planDoc(String owner, String id) =>
      FirebaseFirestore.instance.collection('weekly_plans').doc(owner)
          .collection('weeks').doc(id);

  Future<Map<String, dynamic>> _readPlan(
      DocumentReference<Map<String, dynamic>> doc) async {
    final snapshot = await doc.snapshots(includeMetadataChanges: true)
        .firstWhere((snapshot) => snapshot.exists || !snapshot.metadata.isFromCache)
        .timeout(const Duration(seconds: 12));
    return snapshot.data() ?? {};
  }

  Future<void> _loadMonth({bool clear = false}) async {
    final generation = ++_monthRequest;
    final owner = _uid;
    final month = _visibleMonth;
    if (!mounted) return;
    setState(() {
      _monthLoading = true;
      _monthError = null;
      if (clear) {
        _monthWeeks = {};
        _monthlyIntention = '';
        _monthlyReview = '';
      }
    });
    if (owner.isEmpty) {
      setState(() { _monthLoading = false; _monthError = 'Sign in to view your monthly planner.'; });
      return;
    }
    try {
      final weeks = plannerMonthWeeks(month);
      final results = await Future.wait([
        for (final week in weeks) _readPlan(_planDoc(owner, _key(week))),
        _readPlan(_planDoc(owner, plannerMonthId(month))),
      ]);
      if (!mounted || generation != _monthRequest || owner != _uid) return;
      final monthlyNotes = results.last['notes'];
      setState(() {
        _monthWeeks = {for (var i = 0; i < weeks.length; i++) _key(weeks[i]): results[i]};
        _monthlyIntention = monthlyNotes is Map && monthlyNotes['intention'] is String
            ? monthlyNotes['intention'] as String : '';
        _monthlyReview = monthlyNotes is Map && monthlyNotes['monthlyReview'] is String
            ? monthlyNotes['monthlyReview'] as String : '';
        _monthLoading = false;
      });
    } catch (_) {
      if (!mounted || generation != _monthRequest || owner != _uid) return;
      setState(() {
        _monthLoading = false;
        _monthError = 'Your monthly plans could not be loaded. Please try again.';
      });
    }
  }

  Future<void> _saveMonthText(String field, String value) async {
    if (_monthSaving || _monthLoading || _monthError != null || _uid.isEmpty) return;
    final owner = _uid;
    final month = _visibleMonth;
    setState(() => _monthSaving = true);
    try {
      // The existing Firestore rules validate this shape. A merge preserves
      // the other monthly field even when it is edited on a second device.
      await _planDoc(owner, plannerMonthId(month)).set({
        'goals': <dynamic>[], 'tasks': <dynamic>[], 'groceries': <dynamic>[],
        'meals': <String, dynamic>{}, 'review': '',
        'notes': {field: value},
        'sharing': {'tasks': false, 'meals': false, 'schedule': false},
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (!mounted || _uid != owner || plannerMonthId(_visibleMonth) != plannerMonthId(month)) return;
      setState(() {
        if (field == 'intention') {
          _monthlyIntention = value;
          section = 'Overview';
        } else {
          _monthlyReview = value;
          section = 'Monthly Review';
        }
      });
      _msg(field == 'intention' ? 'Monthly intention saved.' : 'Monthly review saved.');
    } catch (_) {
      if (mounted && _uid == owner) _msg('Could not save. Your draft is still here.');
    } finally {
      if (mounted) setState(() => _monthSaving = false);
    }
  }

  void _returnToPlanner() {
    if (_monthSaving) return;
    final changed = plannerMonthId(_visibleMonth) != plannerMonthId(selectedDay);
    setState(() {
      section = 'Overview';
      if (_monthView) {
        daySelected = true;
        _visibleMonth = DateTime(selectedDay.year, selectedDay.month);
      }
    });
    if (_monthView && changed) unawaited(_loadMonth(clear: true));
  }

  void _setPlannerMode(bool month) {
    final changed = plannerMonthId(_visibleMonth) != plannerMonthId(selectedDay);
    setState(() {
      _monthView = month;
      _visibleMonth = DateTime(selectedDay.year, selectedDay.month);
      if (month) daySelected = true;
    });
    if (month) _loadMonth(clear: changed);
  }

  void _selectCalendarDay(DateTime day) {
    final nextWeek = _monday(day);
    final needsWeek = !_same(weekStart, nextWeek);
    setState(() {
      selectedDay = plannerDate(day);
      weekStart = nextWeek;
      daySelected = true;
      _draftTaskDay = selectedDay;
    });
    if (needsWeek) _load();
  }

  void _moveMonth(int offset) {
    if (_monthSaving) return;
    final next = DateTime(_visibleMonth.year, _visibleMonth.month + offset);
    setState(() => _visibleMonth = next);
    _selectCalendarDay(next);
    _loadMonth(clear: true);
  }

  Iterable<Map<String, dynamic>> get _datedMonthTasks sync* {
    final weeks = {..._monthWeeks};
    if (!loading && _loadError == null && plannerMonthWeeks(_visibleMonth).any((d) => _same(d, weekStart))) {
      weeks[_weekId] = {'tasks': tasks, 'notes': notes, 'meals': meals};
    }
    for (final week in weeks.values) {
      for (final task in _list(week['tasks'])) {
        final day = DateTime.tryParse(task['day']?.toString() ?? '');
        if (day != null && day.year == _visibleMonth.year && day.month == _visibleMonth.month) {
          yield task;
        }
      }
    }
  }

  Set<String> get _monthPlanDays {
    final days = _datedMonthTasks.map((t) => t['day'].toString()).toSet();
    final weeks = {..._monthWeeks, if (!loading && _loadError == null) _weekId: {'notes': notes, 'meals': meals}};
    for (final week in weeks.values) {
      for (final field in ['notes', 'meals']) {
        final values = week[field];
        if (values is! Map) continue;
        for (final entry in values.entries) {
          final day = DateTime.tryParse(entry.key.toString());
          if (day != null && day.year == _visibleMonth.year && day.month == _visibleMonth.month &&
              entry.value is String && (entry.value as String).trim().isNotEmpty) {
            days.add(_key(day));
          }
        }
      }
    }
    return days;
  }

  Widget _plannerModeTabs() => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: PlannerPalette.tab,
      border: Border.all(color: PlannerPalette.gold), borderRadius: BorderRadius.circular(30)),
    child: Row(children: [
      _modeButton('Week', !_monthView, () => _setPlannerMode(false)),
      _modeButton('Month', _monthView, () => _setPlannerMode(true)),
      _modeButton('Monthly Review', false, () {
        _setPlannerMode(true);
        setState(() => section = 'Monthly Review');
      }),
    ]),
  );

  Widget _modeButton(String label, bool active, VoidCallback action) => Expanded(
    flex: label == 'Monthly Review' ? 3 : 2,
    child: Semantics(selected: active, child: Material(
      color: active ? sage : Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(onTap: action, borderRadius: BorderRadius.circular(26),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
          child: Center(child: Text(label, textAlign: TextAlign.center,
            style: TextStyle(color: active ? Colors.white : sage,
              fontWeight: FontWeight.w600))))),
    )),
  );

  Widget _monthBar() => Row(children: [
    IconButton(tooltip: 'Previous month', onPressed: _monthSaving ? null : () => _moveMonth(-1),
      icon: const Icon(Icons.chevron_left, color: sage)),
    Expanded(child: Text('${_month(_visibleMonth.month)} ${_visibleMonth.year}',
      textAlign: TextAlign.center, style: GoogleFonts.playfairDisplay(
        fontSize: 22, color: ink, fontWeight: FontWeight.w600))),
    IconButton(tooltip: 'Next month', onPressed: _monthSaving ? null : () => _moveMonth(1),
      icon: const Icon(Icons.chevron_right, color: sage)),
    TextButton(onPressed: _monthSaving ? null : () {
      final now = plannerDate(DateTime.now());
      setState(() => _visibleMonth = DateTime(now.year, now.month));
      _selectCalendarDay(now);
      _loadMonth(clear: true);
    }, child: const Text('Today')),
  ]);

  Widget _monthStatus() => _monthError != null
    ? Column(children: [Text(_monthError!, textAlign: TextAlign.center),
        TextButton.icon(onPressed: () => _loadMonth(clear: true),
          icon: const Icon(Icons.refresh), label: const Text('Try again'))])
    : const Padding(padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator(color: sage)));

  Widget _plannerHeading(String title, {Widget? action}) => Row(children: [
    Expanded(child: Text(title, style: GoogleFonts.playfairDisplay(
      fontSize: 21, fontWeight: FontWeight.w600, color: ink))),
    if (action != null) action,
  ]);

  void _openMonthlyEditor(bool intention) {
    if (_monthLoading || _monthError != null) return;
    _monthDraft.text = intention ? _monthlyIntention : _monthlyReview;
    setState(() => section = intention ? 'Monthly Intention' : 'Edit Monthly Review');
  }

  Widget _monthlyOverview() {
    final dayTasks = <int>[
      for (var i = 0; i < tasks.length; i++)
        if (tasks[i]['day'] == _key(selectedDay)) i,
    ];
    final upcoming = _datedMonthTasks.where((task) =>
      (task['day'].toString()).compareTo(_key(selectedDay)) > 0 && task['done'] != true).toList()
      ..sort((a, b) => (a['day'] as String).compareTo(b['day'] as String));
    final today = _same(selectedDay, DateTime.now());
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _monthBar(),
      PlannerMonthCalendar(month: _visibleMonth, selectedDay: selectedDay,
        daysWithPlans: _monthPlanDays, onSelect: _selectCalendarDay),
      Row(children: [
        const Expanded(child: Divider(color: PlannerPalette.oliveLine, height: 18)),
        const PlannerArt(PlannerIllustration.botanical, size: 42),
      ]),
      if (_monthLoading || _monthError != null) _monthStatus()
      else ...[
        Material(color: PlannerPalette.intention, borderRadius: BorderRadius.circular(16),
          child: InkWell(borderRadius: BorderRadius.circular(16),
            onTap: () => _openMonthlyEditor(true),
            child: Padding(padding: const EdgeInsets.all(11), child: Row(children: [
              const PlannerArt(PlannerIllustration.sprig, size: 58),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Monthly intention', style: const TextStyle(fontFamily: 'VillagePlusDisplay',
                  fontSize: 19, fontWeight: FontWeight.w700, color: ink)),
                const SizedBox(height: 5),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFFF6F5E9),
                    border: Border.all(color: const Color(0xFFB0BA98)),
                    borderRadius: BorderRadius.circular(10)),
                  child: Row(children: [
                    Expanded(child: Text(_monthlyIntention.isEmpty ? 'Set an intention for this month' : _monthlyIntention,
                      maxLines: 3, overflow: TextOverflow.ellipsis)),
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_outlined, color: sage, size: 18),
                  ]),
                ),
              ])),
            ])))),
        const SizedBox(height: 14),
        _plannerHeading(today ? 'One thing today' : '${_month(selectedDay.month)} ${selectedDay.day}',
          action: TextButton.icon(onPressed: () {
            setState(() => daySelected = true);
            _openTaskPage();
          }, icon: const Icon(Icons.add, size: 18), label: const Text('Add task'))),
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (dayTasks.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Nothing planned for this day yet.', style: TextStyle(color: sage))),
            for (final i in dayTasks.take(4))
              CheckboxListTile(contentPadding: EdgeInsets.zero, dense: true,
                controlAffinity: ListTileControlAffinity.leading, activeColor: sage,
                title: Text(tasks[i]['title']?.toString() ?? '',
                  style: TextStyle(decoration: tasks[i]['done'] == true ? TextDecoration.lineThrough : null)),
                value: tasks[i]['done'] == true, onChanged: (_) => _toggle(tasks, i)),
            if (dayTasks.length > 4)
              TextButton(onPressed: () {
                setState(() => daySelected = true);
                _openTaskPage();
              }, child: const Text('See all tasks')),
            if (notes[_key(selectedDay)] is String)
              Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(notes[_key(selectedDay)] as String)),
            if (meals[_key(selectedDay)] is String)
              Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text('Meals: ${meals[_key(selectedDay)]}')),
          ])),
          if (MediaQuery.textScalerOf(context).scale(16) <= 21) ...[
            const SizedBox(width: 5),
            const PlannerArt(PlannerIllustration.tea, size: 92),
          ],
        ]),
        const Divider(color: PlannerPalette.oliveLine),
        _plannerHeading('Looking ahead'),
        if (upcoming.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('No upcoming dated tasks this month.', style: TextStyle(color: sage))),
        for (final task in upcoming.take(3))
          ListTile(contentPadding: EdgeInsets.zero, dense: true,
            leading: Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: PlannerPalette.intention, borderRadius: BorderRadius.circular(16)),
              child: Text(MaterialLocalizations.of(context).formatShortMonthDay(
                DateTime.parse(task['day'].toString())), style: const TextStyle(color: sage))),
            title: Text(task['title']?.toString() ?? ''),
            onTap: () => _selectCalendarDay(DateTime.parse(task['day'].toString()))),
      ],
      const SizedBox(height: 12),
    ]);
  }

  Widget _monthlyReviewPage() {
    if (_monthLoading || _monthError != null) return _monthStatus();
    final dated = _datedMonthTasks.toList();
    final completed = dated.where((task) => task['done'] == true).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _plannerHeading('Reflect and reset'),
      const SizedBox(height: 12),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$completed of ${dated.length} dated tasks completed',
          style: const TextStyle(fontWeight: FontWeight.w600, color: sage)),
        const SizedBox(height: 6),
        Text(_monthlyIntention.isEmpty ? 'No monthly intention set.' : 'Your intention: $_monthlyIntention'),
        const SizedBox(height: 12),
        Text(_monthlyReview.isEmpty ? 'What went well? What felt difficult? What do you want to carry into next month?' : _monthlyReview),
        const SizedBox(height: 12),
        FilledButton.icon(onPressed: () => _openMonthlyEditor(false),
          icon: const Icon(Icons.edit_outlined), label: Text(_monthlyReview.isEmpty ? 'Write a review' : 'Edit review')),
      ])),
    ]);
  }

  Widget _monthlyEditor(bool intention) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _plannerHeading(intention ? 'What matters this month?' : 'Your monthly reflection'),
    const SizedBox(height: 8),
    Text(intention ? 'Choose an intention to guide your month.' :
      'Celebrate what went well, reflect on what was challenging, and decide what to carry forward.'),
    const SizedBox(height: 12),
    TextField(controller: _monthDraft, enabled: !_monthSaving,
      minLines: intention ? 2 : 8, maxLines: null, maxLength: intention ? 180 : 2000,
      decoration: InputDecoration(filled: true, fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        hintText: intention ? 'Make room for what matters…' : 'Write your reflection…')),
    const SizedBox(height: 12),
    FilledButton.icon(onPressed: _monthSaving ? null : () => _saveMonthText(
        intention ? 'intention' : 'monthlyReview', _monthDraft.text.trim()),
      icon: const Icon(Icons.save_outlined), label: Text(_monthSaving ? 'Saving…' : 'Save')),
  ]);

  Widget _plannerShortcuts() {
    final tiles = [
      PlannerShortcutCard(illustration: PlannerIllustration.groceries, title: 'Meals & groceries',
        tint: PlannerPalette.peach, onTap: () => setState(() => section = 'Meal Planner')),
      PlannerShortcutCard(illustration: PlannerIllustration.calendar, title: 'Tasks & appointments',
        tint: PlannerPalette.sage, onTap: () => setState(() => section = 'Tasks & Schedule')),
      PlannerShortcutCard(illustration: PlannerIllustration.circle, title: 'Share with Circle',
        tint: PlannerPalette.lavender, onTap: () => setState(() => section = 'Shared Planning')),
      PlannerShortcutCard(illustration: PlannerIllustration.reflection, title: 'Weekly reflection',
        tint: PlannerPalette.blue, onTap: () => setState(() => section = 'Weekly Review')),
    ];
    return Column(children: [
      LayoutBuilder(builder: (context, constraints) {
        if (constraints.maxWidth < 330 || MediaQuery.textScalerOf(context).scale(16) > 21) {
          return Column(children: [
            for (final tile in tiles) Padding(padding: const EdgeInsets.only(bottom: 8), child: tile),
          ]);
        }
        return Column(children: [
          for (var i = 0; i < tiles.length; i += 2)
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [Expanded(child: tiles[i]), const SizedBox(width: 8), Expanded(child: tiles[i+1])])),
        ]);
      }),
      PlannerShortcutCard(illustration: PlannerIllustration.review, title: 'Monthly Review',
        detail: 'Reflect and reset for the month ahead', tint: PlannerPalette.review,
        onTap: () { _setPlannerMode(true); setState(() => section = 'Monthly Review'); }),
    ]);
  }

  PreferredSizeWidget _plannerHeader() {
    const forest = Color(0xFF103A23);
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    // Use the same 768-wide canvas and fit as Growth Studio. The enclosing
    // PlannerViewport scale is accounted for so the visible sizes match.
    final media = MediaQuery.of(context);
    final viewportScale = media.size.width < 600 &&
        media.textScaler.scale(1) <= 1.3 ? .85 : 1.0;
    final scale = media.size.width / viewportScale / 768;
    return AppBar(
      backgroundColor: cream,
      foregroundColor: forest,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: large ? 100 : 100 * scale,
      automaticallyImplyLeading: false,
      titleSpacing: 0,
      title: FittedBox(
        fit: BoxFit.fitWidth,
        child: SizedBox(
          width: 768,
          height: 100,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const GrowthLeafSprig(),
                      const SizedBox(width: 12),
                      Text('Ask the Village',
                        style: TextStyle(
                          fontFamily: 'VillagePlusDisplay',
                          color: forest, fontSize: large ? 20 : 26)),
                      const SizedBox(width: 12),
                      const GrowthLeafSprig(mirrored: true),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text('Plan My Week',
                    style: TextStyle(
                      fontFamily: 'VillagePlusDisplay',
                      color: forest, fontSize: large ? 29 : 44, height: 1.05)),
                ],
              ),
              Positioned(
                left: 14,
                bottom: 8,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final start = weekStart;
    final weekTasks = tasks.where((t) {
      final dayKey = t['day'] as String?;
      if (dayKey == null || dayKey.isEmpty) return true;
      final d = DateTime.tryParse(dayKey);
      return d != null && !d.isBefore(start) && d.isBefore(start.add(const Duration(days: 7)));
    }).toList();
    final complete = weekTasks.where((t) => t['done'] == true).length;
    final selectedDayTasks = tasks.where((t) => t['day'] == _key(selectedDay)).toList();
    final selectedDayComplete = selectedDayTasks.where((t) => t['done'] == true).length;
    return PopScope(
      canPop: section == 'Overview' && !_monthSaving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && section != 'Overview' && !_monthSaving) {
          _returnToPlanner();
        }
      },
      child: PlannerViewport(child: Scaffold(
        backgroundColor: cream,
        appBar: section == 'Overview'
             ? (VillageRootTabLayout.hasHeader(context) ? null : _plannerHeader())
             : AppBar(backgroundColor: cream, foregroundColor: ink, elevation: 0,
          leading: section == 'Overview' ? null : IconButton(
            tooltip: 'Back to Plan My Week',
            onPressed: _monthSaving ? null : _returnToPlanner,
            icon: const Icon(Icons.arrow_back)),
          title: Text(section == 'Overview' ? 'Plan My Week'
            : section == 'Task List' ? (daySelected ? '${_weekday(selectedDay)} tasks' : 'This Week’s Tasks')
            : section == 'Weekly Reflection' ? 'Weekly Review' : section,
          style: GoogleFonts.playfairDisplay(color: ink, fontWeight: FontWeight.w600)),
        actions: [if (section != 'Overview') IconButton(
          tooltip: 'Planner home', onPressed: _monthSaving ? null : _returnToPlanner,
          icon: const Icon(Icons.home_outlined))]),
      body: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: loading ? const Center(child: CircularProgressIndicator(color: sage))
          : _loadError != null
            ? Center(child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_loadError!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(onPressed: _load,
                    icon: const Icon(Icons.refresh), label: const Text('Try again')),
                ])))
          : ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 16), children: [
            if (section == 'Overview') ...[
              _plannerModeTabs(),
              const SizedBox(height: 8),
              if (_monthView) _monthlyOverview()
              else ...[
                _weekBar(),
                _days(),
                const SizedBox(height: 12),
                _weeklySummary(daySelected ? selectedDayComplete : complete,
                  daySelected ? selectedDayTasks.length : weekTasks.length,
                  title: daySelected ? _weekday(selectedDay) : 'Your week'),
                const SizedBox(height: 12),
                _weeklyFocus(),
                const SizedBox(height: 12),
              ],
              _plannerShortcuts(),
            ] else if (section == 'Monthly Review') ...[
              _monthBar(), _monthlyReviewPage(),
            ] else if (section == 'Monthly Intention') _monthlyEditor(true)
            else if (section == 'Edit Monthly Review') _monthlyEditor(false)
            else ...[
              _weekBar(), _section(),
            ],
          ]),
      )),
      )),
    );
  }

  Widget _weekBar() => Row(children: [
    IconButton(onPressed: () => _moveWeek(-1), icon: const Icon(Icons.chevron_left)),
    Expanded(child: Center(child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
      '${_month(weekStart.month)} ${weekStart.day} – ${_month(weekStart.add(const Duration(days: 6)).month)} ${weekStart.add(const Duration(days: 6)).day}',
      style: GoogleFonts.playfairDisplay(fontSize: 17, fontWeight: FontWeight.w600),
      maxLines: 1, softWrap: false)))),
    IconButton(onPressed: () => _moveWeek(1), icon: const Icon(Icons.chevron_right)),
    TextButton(onPressed: () {
      final now = DateTime.now();
      setState(() {
        weekStart = _monday(now);
        selectedDay = DateTime(now.year, now.month, now.day);
        daySelected = _monthView;
        _draftTaskDay = null;
        _visibleMonth = DateTime(now.year, now.month);
      });
      _load();
      if (_monthView) _loadMonth(clear: true);
    }, child: const Text('Today', style: TextStyle(color: sage))),
  ]);

  Widget _weeklySummary(int done, int total, {String title = 'Your week'}) =>
    _card(Row(children: [
    SizedBox(width: 42, height: 42, child: Stack(alignment: Alignment.center, children: [
      CircularProgressIndicator(value: total == 0 ? 0 : done / total,
        strokeWidth: 4, color: PlannerPalette.gold, backgroundColor: const Color(0xFFDCC28C)),
      Icon(total == 0 ? Icons.calendar_today_outlined : Icons.check,
        color: sage, size: 17),
    ])),
    const SizedBox(width: 12),
    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: GoogleFonts.playfairDisplay(
          fontSize: 17, fontWeight: FontWeight.w600, color: ink)),
        Text('$total tasks planned · $done completed',
          style: const TextStyle(fontSize: 12, color: ink)),
        if (total == 0) const Text('Add your first task to start planning.',
          style: TextStyle(fontSize: 11, color: sage)),
      ])),
    const SizedBox(width: 6),
    OutlinedButton.icon(
      onPressed: _openTaskPage,
      style: OutlinedButton.styleFrom(side: const BorderSide(color: PlannerPalette.gold)),
      icon: const Icon(Icons.add, color: sage),
      label: const Text('Add task', style: TextStyle(color: sage))),
  ]));

  Widget _weeklyFocus() => _card(Column(crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(children: [
        Expanded(child: Text('Weekly focus', style: GoogleFonts.playfairDisplay(
          fontSize: 20, fontWeight: FontWeight.w600, color: ink))),
        TextButton.icon(onPressed: () => _add(goals, 'Add a weekly priority'),
          icon: const Icon(Icons.add, size: 17), label: const Text('Add')),
      ]),
      if (goals.isEmpty)
        const Padding(padding: EdgeInsets.only(bottom: 4),
          child: Text('Choose a few priorities to guide your week.'))
      else
        for (var i = 0; i < goals.length; i++) _row(goals, i),
    ]));

  Widget _days() => Column(children: [
    Row(children: [for (var i = 0; i < 7; i++)
      Expanded(child: GestureDetector(
        onTap: () => setState(() {
          final tappedDay = weekStart.add(Duration(days: i));
          final wasSelected = daySelected && _same(selectedDay, tappedDay);
          selectedDay = tappedDay;
          daySelected = !wasSelected;
          _draftTaskDay = daySelected ? tappedDay : null;
        }),
        child: Container(margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: daySelected && _same(selectedDay, weekStart.add(Duration(days: i)))
              ? sage : Colors.white,
            borderRadius: BorderRadius.circular(18)),
          child: Column(children: [
            Text(_shortDay(weekStart.add(Duration(days: i))).substring(0, 1),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500,
                color: daySelected && _same(selectedDay, weekStart.add(Duration(days: i)))
                  ? Colors.white : ink)),
            const SizedBox(height: 3),
            Text('${weekStart.add(Duration(days: i)).day}',
              style: TextStyle(fontWeight: FontWeight.w700,
                color: daySelected && _same(selectedDay, weekStart.add(Duration(days: i)))
                  ? Colors.white : ink)),
          ])),
      ))]),
    if (daySelected)
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(
        onPressed: () => setState(() => daySelected = false),
        icon: const Icon(Icons.calendar_view_week_outlined),
        label: const Text('Show whole week'))),
  ]);

  Widget _section() {
    if (section == 'Weekly Goals') return _card(Column(children: [
      _heading('Top Priorities', () => _add(goals, 'Add a weekly priority')),
      if (goals.isEmpty) const Text('Set the priorities you want to focus on this week.'),
      for (var i = 0; i < goals.length; i++) _row(goals, i),
    ]));
    if (section == 'Task List') return _taskListPage();
    if (section == 'Tasks & Schedule') {
      final items = tasks.where((t) => !daySelected
        || t['day'] == _key(selectedDay)).toList();
      return Column(children: [
        _days(), const SizedBox(height: 12),
        _card(Column(children: [
          _heading(daySelected ? '${_weekday(selectedDay)} tasks' : 'This week’s tasks', _openTaskPage),
          if (items.isEmpty) Text(daySelected
            ? 'Nothing planned for this day.' : 'Nothing planned for this week.'),
          if (items.isNotEmpty) ...[
            const Align(alignment: Alignment.centerLeft,
              child: Padding(
                padding: EdgeInsets.only(top: 2, bottom: 4),
                child: Text('Swipe left to delete · drag the handle to reorder',
                  style: TextStyle(color: sage, fontSize: 12)),
              )),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: items.length,
              onReorder: _reorderDayTasks,
              itemBuilder: (context, position) {
                final task = items[position];
                final taskIndex = tasks.indexOf(task);
                return _swipeDeleteTask(
                  key: ObjectKey(task),
                  onDelete: () => _remove(tasks, taskIndex),
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    decoration: BoxDecoration(color: Colors.white,
                      border: Border.all(color: line),
                      borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Checkbox(value: task['done'] == true, activeColor: sage,
                        onChanged: (_) => _toggle(tasks, taskIndex)),
                      Expanded(child: Text(task['title'] as String? ?? '',
                        style: TextStyle(
                          decoration: task['done'] == true
                            ? TextDecoration.lineThrough : null))),
                      ReorderableDragStartListener(index: position,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                          child: Icon(Icons.drag_handle, color: sage))),
                    ]),
                  ),
                );
              },
            ),
          ],
          TextButton.icon(onPressed: _openTaskPage,
            icon: const Icon(Icons.notes_outlined), label: const Text('Open full task list')),
        ])),
      ]);
    }
    if (section == 'Meal Planner') return _mealPlannerSection();
    if (section == 'Grocery List') return _card(Column(children: [
      _heading('Grocery List', () => _add(groceries, 'Add grocery item')),
      if (groceries.isEmpty) const Text('Add items you need for the week.'),
      for (var i = 0; i < groceries.length; i++) _row(groceries, i),
      if (groceries.isNotEmpty) Text('${groceries.where((g) => g['done'] == true).length} of ${groceries.length} checked',
        style: const TextStyle(color: sage, fontSize: 12)),
    ]));
    if (section == 'Weekly Reflection') return _weeklyReflectionEditor();
    if (section == 'Weekly Review') return _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('How did your week go?', style: GoogleFonts.playfairDisplay(fontSize: 20, fontWeight: FontWeight.w600)),
      const SizedBox(height: 8), Text(review.isEmpty
        ? 'Celebrate what went well and prepare for next week.' : review),
      const SizedBox(height: 10),
      FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: sage),
        onPressed: _openReviewEditor, icon: const Icon(Icons.edit_outlined),
        label: Text(review.isEmpty ? 'Write a reflection' : 'Edit reflection')),
    ]));
    if (section == 'Shared Planning') return _sharedPlanning();
    return const SizedBox.shrink();
  }

  Widget _sharedPlanning() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    _card(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(width: 52, height: 52, decoration: const BoxDecoration(
        color: Color(0xFFE8EBDD), shape: BoxShape.circle),
        child: const Icon(Icons.lock_outline, color: sage, size: 27)),
      const SizedBox(width: 14),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Your plan stays yours', style: GoogleFonts.playfairDisplay(
          fontSize: 19, color: ink, fontWeight: FontWeight.w600)),
        const SizedBox(height: 5),
        const Text('Choose what to share. Only people you send your private link to can view it.'),
      ])),
    ])),
    const SizedBox(height: 16),
    Text('Sharing with', style: GoogleFonts.playfairDisplay(fontSize: 21,
      color: ink, fontWeight: FontWeight.w600)),
    const SizedBox(height: 4),
    const Text('Share with someone in your Circle, or send a private link to anyone.'),
    const SizedBox(height: 10),
    _card(Row(children: [
      const CircleAvatar(backgroundColor: Color(0xFFE8EBDD),
        child: Icon(Icons.link, color: sage)),
      const SizedBox(width: 10),
      Expanded(child: Text(shareToken == null ? 'No one has access yet'
        : 'Anyone you send this link to', style: const TextStyle(fontWeight: FontWeight.w600))),
      if (shareToken != null) IconButton(tooltip: 'Revoke link',
        onPressed: _revokeShareLink, icon: const Icon(Icons.close, color: sage)),
    ])),
    Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(
      onPressed: _addSomeone,
      icon: const Icon(Icons.add, color: sage),
      label: const Text('Add someone'),
    )),
    const SizedBox(height: 16),
    Text('Choose what to share', style: GoogleFonts.playfairDisplay(fontSize: 21,
      color: ink, fontWeight: FontWeight.w600)),
    const SizedBox(height: 4),
    const Text('You can share individual parts of your plan.'),
    const SizedBox(height: 10),
    _card(Column(children: [
      _shareSwitch(Icons.checklist, 'Tasks', 'Share your to-dos and progress.', shareTasks,
        (value) => setState(() => shareTasks = value)),
      const Divider(height: 18),
      _shareSwitch(Icons.restaurant_outlined, 'Meals & grocery list',
        'Share your meal plan and grocery list.', shareMeals,
        (value) => setState(() => shareMeals = value)),
      const Divider(height: 18),
      _shareSwitch(Icons.calendar_month_outlined, 'Weekly schedule',
        'Share your daily notes and schedule.', shareSchedule,
        (value) => setState(() => shareSchedule = value)),
    ])),
    const SizedBox(height: 14),
    _card(Row(children: [
      const Icon(Icons.visibility_outlined, color: sage),
      const SizedBox(width: 12),
      const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('View only', style: TextStyle(fontWeight: FontWeight.w600)),
        Text('People with the link cannot change your plan.'),
      ])),
    ])),
    const SizedBox(height: 14),
    if (shareToken == null)
      SizedBox(width: double.infinity, child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: sage, padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: _createAndShareLink, icon: const Icon(Icons.ios_share),
        label: const Text('Create link and share')))
    else ...[
      SizedBox(width: double.infinity, child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: sage, padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: _saveShareSettings, icon: const Icon(Icons.check),
        label: const Text('Save sharing settings'))),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, child: FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: sage.withValues(alpha: .92), padding: const EdgeInsets.symmetric(vertical: 14)),
        onPressed: _shareExistingLink, icon: const Icon(Icons.ios_share),
        label: const Text('Share with someone'))),
      const SizedBox(height: 8),
      SizedBox(width: double.infinity, child: OutlinedButton.icon(
        onPressed: _copyShareLink, icon: const Icon(Icons.copy),
        label: const Text('Copy private link'))),
      const SizedBox(height: 8),
      TextButton(onPressed: _revokeShareLink,
        child: const Text('Revoke access', style: TextStyle(color: sage))),
    ],
    const SizedBox(height: 4),
    const Text('Anyone who receives the link can view the selected sections. You can revoke it anytime.',
      style: TextStyle(fontSize: 12, color: Colors.black54)),
  ]);

  Widget _shareSwitch(IconData icon, String title, String detail, bool value,
      ValueChanged<bool> onChanged) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Container(width: 44, height: 44, decoration: const BoxDecoration(
        color: Color(0xFFE8EBDD), shape: BoxShape.circle),
        child: Icon(icon, color: sage)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(detail, style: const TextStyle(fontSize: 12, color: Colors.black54)),
      ])),
      Switch(value: value, activeColor: sage, onChanged: onChanged),
    ]));

  String _newShareToken() {
    final random = Random.secure();
    return List<int>.generate(32, (_) => random.nextInt(256))
      .map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  Map<String, dynamic> _sharePayload() {
    final payload = <String, dynamic>{};
    if (shareTasks) payload['tasks'] = tasks;
    if (shareMeals) {
      payload['meals'] = meals;
      payload['groceries'] = groceries;
    }
    if (shareSchedule) payload['notes'] = notes;
    return payload;
  }

  Future<bool> _syncShareLink() async {
    final token = shareToken;
    if (token == null) return true;
    final ref = FirebaseFirestore.instance.collection('weekly_plan_shares').doc(token);
    final payload = _sharePayload();
    final encodedSize = payload.toString().length;
    if (encodedSize > 700000) {
      _msg('This plan is too large to share as one link.');
      return false;
    }
    await ref.set({
      'ownerUid': _uid,
      'weekLabel': '${_month(weekStart.month)} ${weekStart.day} – ${_month(weekStart.add(const Duration(days: 6)).month)} ${weekStart.add(const Duration(days: 6)).day}',
      'payload': payload,
      'updatedAt': FieldValue.serverTimestamp(),
      'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(days: 30))),
    });
    return true;
  }

  String _shareUrl() => 'https://askthevillage.app/?sharedPlan=$shareToken';

  Future<void> _addSomeone() async {
    if (_uid.isEmpty) {
      _msg('Sign in to share your weekly plan.');
      return;
    }
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Who would you like to share with?',
                style: GoogleFonts.playfairDisplay(
                  color: ink, fontSize: 23, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              const Text('Choose a Circle member or share a private link.'),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE8EBDD),
                  child: Icon(Icons.people_outline, color: sage)),
                title: const Text('Someone from My Circle',
                  style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Send it in a private Circle message.'),
                onTap: () => Navigator.pop(sheetContext, 'circle'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: Color(0xFFE8EBDD),
                  child: Icon(Icons.link, color: sage)),
                title: const Text('Share by private link',
                  style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Send by text, email, or any app.'),
                onTap: () => Navigator.pop(sheetContext, 'link'),
              ),
            ],
          ),
        ),
      ),
    );

    if (!mounted) return;
    if (choice == 'circle') await _chooseCircleMember();
    if (choice == 'link') await _shareByLink();
  }

  Future<void> _chooseCircleMember() async {
    final height = (MediaQuery.sizeOf(context).height * .68)
        .clamp(280.0, 560.0).toDouble();
    final selection = await showModalBottomSheet<Object?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: cream,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Share with your Circle',
                  style: GoogleFonts.playfairDisplay(
                    color: ink, fontSize: 24, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                const Text('Choose who should receive the private link.'),
                const SizedBox(height: 12),
                Expanded(
                  child: StreamBuilder<List<CirclePerson>>(
                    stream: _circleService.members(),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text('Your Circle could not be loaded right now.'));
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final members = snapshot.data!;
                      if (members.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.people_outline, size: 36, color: sage),
                              const SizedBox(height: 10),
                              const Text('Your Circle is empty.',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                              const SizedBox(height: 4),
                              const Text('You can still share a private link with anyone.'),
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.pop(sheetContext, 'share_link'),
                                icon: const Icon(Icons.link),
                                label: const Text('Share by link'),
                              ),
                            ],
                          ),
                        );
                      }
                      return ListView.separated(
                        itemCount: members.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final member = members[index];
                          final username = member.username.startsWith('@')
                              ? member.username : '@${member.username}';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: CircleAvatar(
                              backgroundColor: const Color(0xFFE8EBDD),
                              backgroundImage: member.photoUrl.isEmpty
                                  ? null : NetworkImage(member.photoUrl),
                              child: member.photoUrl.isEmpty
                                  ? Text(username.substring(1, 2).toUpperCase(),
                                      style: const TextStyle(color: sage, fontWeight: FontWeight.w700))
                                  : null,
                            ),
                            title: Text(username,
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: member.status.isEmpty ? null : Text(member.status),
                            trailing: const Icon(Icons.send_outlined, color: sage),
                            onTap: () => Navigator.pop(sheetContext, member),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!mounted || selection == null) return;
    if (selection == 'share_link') {
      await _shareByLink();
    } else if (selection is CirclePerson) {
      await _sendPlanToCircleMember(selection);
    }
  }

  bool get _hasShareSelection => shareTasks || shareMeals || shareSchedule;

  Future<bool> _ensureShareLink() async {
    if (!_hasShareSelection) {
      _msg('Turn on at least one section to share.');
      return false;
    }
    if (_uid.isEmpty) {
      _msg('Sign in to create a sharing link.');
      return false;
    }
    final createdToken = shareToken == null;
    if (createdToken) setState(() => shareToken = _newShareToken());
    try {
      if (await _save()) return true;
    } on FirebaseException catch (e) {
      _msg('Could not create the sharing link: ${e.message ?? e.code}');
    }
    if (createdToken && mounted) {
      setState(() => shareToken = null);
      await _save();
    }
    return false;
  }

  Future<void> _shareByLink() async {
    if (await _ensureShareLink() && mounted) await _shareExistingLink();
  }

  Future<void> _sendPlanToCircleMember(CirclePerson member) async {
    if (!await _ensureShareLink() || !mounted) return;
    try {
      await _circleService.sendMessage(
        recipient: member,
        text: 'I shared my weekly plan with you. You can view it here: ${_shareUrl()}',
      );
      if (mounted) _msg('Your weekly plan was sent to @${member.username.replaceFirst('@', '')}.');
    } on Object {
      if (mounted) {
        _msg('The link is ready, but it could not be sent. You can try again or copy it below.');
      }
    }
  }

  Future<void> _createAndShareLink() async {
    await _shareByLink();
  }

  Future<void> _saveShareSettings() async {
    if (!shareTasks && !shareMeals && !shareSchedule) {
      _msg('Turn on at least one section to share.'); return;
    }
    if (await _save() && mounted) _msg('Sharing settings saved.');
  }

  Future<void> _shareExistingLink() async {
    if (shareToken == null) return;
    await Share.share(_shareUrl(), subject: 'My shared weekly plan');
  }

  Future<void> _copyShareLink() async {
    if (shareToken == null) return;
    await Clipboard.setData(ClipboardData(text: _shareUrl()));
    _msg('Private link copied.');
  }

  Future<void> _revokeShareLink() async {
    final token = shareToken;
    if (token == null) return;
    try {
      await FirebaseFirestore.instance.collection('weekly_plan_shares').doc(token).delete();
      setState(() => shareToken = null);
      await _save();
      _msg('Link access revoked.');
    } on FirebaseException catch (e) {
      _msg('Could not revoke the link: ${e.message ?? e.code}');
    }
  }

  Widget _taskDayPicker() {
    final options = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DropdownButtonFormField<DateTime?>(
        value: _draftTaskDay,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Task day (optional)',
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        ),
        hint: const Text('Any day this week'),
        items: [
          const DropdownMenuItem<DateTime?>(
            value: null, child: Text('Any day this week')),
          for (final day in options)
            DropdownMenuItem<DateTime?>(
              value: day,
              child: Text('${_weekday(day)} · ${_month(day.month)} ${day.day}'),
            ),
        ],
        onChanged: (day) => setState(() {
          _draftTaskDay = day;
          daySelected = day != null;
          if (day != null) selectedDay = day;
        }),
      ),
    );
  }

  Widget _taskListPage() {
    final indices = <int>[
      for (var i = 0; i < tasks.length; i++)
        if (!daySelected || tasks[i]['day'] == _key(selectedDay)) i,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _days(),
      const SizedBox(height: 16),
      Text(daySelected ? 'Tasks for ${_weekday(selectedDay)}' : 'This week’s tasks',
        style: GoogleFonts.playfairDisplay(fontSize: 23,
          color: ink, fontWeight: FontWeight.w600)),
      const SizedBox(height: 4),
      Text(indices.isEmpty
        ? (daySelected ? 'A clear page for whatever matters today.' : 'Add tasks you want to track this week.')
        : '${indices.where((i) => tasks[i]['done'] == true).length} of ${indices.length} completed',
        style: const TextStyle(color: sage)),
      if (indices.isNotEmpty) ...[
        const SizedBox(height: 3),
        const Text('Swipe left to delete · drag the handle to reorder',
          style: TextStyle(color: sage, fontSize: 12)),
      ],
      const SizedBox(height: 12),
      _taskDayPicker(),
      Container(
        decoration: BoxDecoration(color: Colors.white,
          border: Border.all(color: line), borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16),
            child: Icon(Icons.circle_outlined, size: 19, color: sage)),
          Expanded(child: TextField(controller: _taskDraft,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _saveTaskDraft(),
            decoration: const InputDecoration(
              hintText: 'Add a task for the week', border: InputBorder.none,
              counterText: '',), maxLength: 180)),
          FilledButton.icon(
            onPressed: _saveTaskDraft,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add')),
          const SizedBox(width: 6),
        ]),
      ),
      const SizedBox(height: 8),
      if (indices.isEmpty)
        _card(Text(daySelected
          ? 'Your list will appear here. New tasks will be added to ${_weekday(selectedDay)}.'
          : 'Your list will appear here. New tasks will be added to the week. Drag items to put them in the order you want.'))
      else
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: indices.length,
          onReorder: _reorderDayTasks,
          itemBuilder: (context, position) {
            final taskIndex = indices[position];
            final task = tasks[taskIndex];
            final done = task['done'] == true;
            return _swipeDeleteTask(
              key: ObjectKey(task),
              onDelete: () => _remove(tasks, taskIndex),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(color: Colors.white,
                  border: Border.all(color: line), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Checkbox(value: done, activeColor: sage,
                    onChanged: (_) => _toggle(tasks, taskIndex)),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(task['title'] as String? ?? '',
                        style: TextStyle(
                          decoration: done ? TextDecoration.lineThrough : null,
                          color: done ? ink.withValues(alpha: .55) : ink)),
                      if (!daySelected)
                        Text(_taskDayLabel(task),
                          style: const TextStyle(fontSize: 12, color: sage)),
                    ],
                  )),
                  ReorderableDragStartListener(index: position,
                    child: const Padding(padding: EdgeInsets.all(12),
                      child: Icon(Icons.drag_handle, color: sage))),
                ]),
              ),
            );
          },
        ),
      const SizedBox(height: 8),
      TextButton.icon(onPressed: () => setState(() => section = 'Tasks & Schedule'),
        icon: const Icon(Icons.calendar_month_outlined),
        label: const Text('Back to schedule')),
    ]);
  }

  Widget _mealPlannerSection() {
    final filters = ['Vegan', 'High Protein', 'Regular Recipes', 'All', 'Saved'];
    final recipes = _recipeFilter == 'Saved'
      ? _mealRecipes.where((recipe) => _savedRecipes.contains(recipe.title)).toList()
      : _recipeFilter == 'All' ? _mealRecipes
      : _mealRecipes.where((recipe) => recipe.tags.contains(_recipeFilter)).toList();
    final plannedMeal = (meals[_activePlanKey] as String?)?.trim() ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _days(), const SizedBox(height: 12),
      _card(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _heading('Meals for ${_activePlanLabel}', _meal),
        Text(plannedMeal.isNotEmpty ? plannedMeal : 'No meals planned yet.'),
        _link(Icons.shopping_cart_outlined,
          'Open Grocery List (${groceries.length} items)',
          () => setState(() => section = 'Grocery List')),
      ])),
      const SizedBox(height: 20),
      Text('Meal ideas', style: GoogleFonts.playfairDisplay(fontSize: 23,
        color: ink, fontWeight: FontWeight.w600)),
      const SizedBox(height: 3),
      Text('Choose a recipe to add to ${_activePlanLabel}, or select a day above. Send ingredients to your grocery list.'),
      const SizedBox(height: 11),
      SingleChildScrollView(scrollDirection: Axis.horizontal,
        child: Row(children: [for (var i = 0; i < filters.length; i++)
          Padding(padding: EdgeInsets.only(right: i == filters.length - 1 ? 0 : 7),
            child: ChoiceChip(label: Text(filters[i]),
              selected: _recipeFilter == filters[i],
              selectedColor: colors[0], labelStyle: TextStyle(color: sage,
                fontWeight: _recipeFilter == filters[i]
                  ? FontWeight.w700 : FontWeight.w500),
              onSelected: (_) => setState(() => _recipeFilter = filters[i]))) ])),
      const SizedBox(height: 12),
      if (_recipeFilter == 'Saved' && recipes.isEmpty)
        const Padding(padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('No saved recipes yet. Tap the bookmark on any recipe photo to save it.')),
      for (final recipe in recipes) ...[
        _recipeCard(recipe), const SizedBox(height: 12),
      ],
    ]);
  }

  Widget _recipeCard(_MealRecipe recipe) => Container(
    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: line),
      borderRadius: BorderRadius.circular(18)),
    child: Material(color: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(onTap: () => _showRecipe(recipe),
        borderRadius: BorderRadius.circular(18),
        child: Padding(padding: const EdgeInsets.all(10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _recipeImage(recipe, showSave: true),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 5, children: [
              for (final tag in recipe.tags) _recipeTag(tag),
              _recipeTag(recipe.prepTime, isTime: true),
            ]),
            const SizedBox(height: 7),
            Text(recipe.title, style: GoogleFonts.playfairDisplay(fontSize: 20,
              color: ink, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            Text(recipe.description, style: const TextStyle(color: ink)),
            const SizedBox(height: 7),
            Text('You’ll need: ${recipe.ingredients.take(3).join(' · ')}',
              maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: sage)),
            const SizedBox(height: 3),
            const Align(alignment: Alignment.centerRight,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('View recipe', style: TextStyle(color: sage,
                  fontWeight: FontWeight.w600)),
                SizedBox(width: 3),
                Icon(Icons.chevron_right, color: sage),
              ])),
          ])))),
  );

  Widget _card(Widget child) => Container(padding: const EdgeInsets.all(15),
    decoration: BoxDecoration(color: Colors.white, border: Border.all(color: line),
      borderRadius: BorderRadius.circular(19)), child: child);

  Widget _heading(String text, VoidCallback add) => Row(children: [
    Expanded(child: Text(text, style: GoogleFonts.playfairDisplay(fontSize: 19, fontWeight: FontWeight.w600))),
    IconButton(onPressed: add, tooltip: 'Add', icon: const Icon(Icons.add, color: sage)),
  ]);

  Widget _swipeDeleteTask({
    required Key key,
    required VoidCallback onDelete,
    required Widget child,
  }) => Dismissible(
    key: key,
    direction: DismissDirection.endToStart,
    onDismissed: (_) => onDelete(),
    background: Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 22),
      alignment: Alignment.centerRight,
      decoration: BoxDecoration(
        color: const Color(0xFFF7E9E5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(Icons.delete_outline, color: Color(0xFF9A4138)),
          SizedBox(width: 6),
          Text('Delete', style: TextStyle(
            color: Color(0xFF9A4138), fontWeight: FontWeight.w600)),
        ],
      ),
    ),
    child: child,
  );

  Widget _row(List<Map<String, dynamic>> list, int i) => ListTile(
    dense: true, contentPadding: EdgeInsets.zero,
    leading: Checkbox(value: list[i]['done'] == true, activeColor: sage,
      onChanged: (_) => _toggle(list, i)),
    title: Text(list[i]['title'] as String? ?? '',
      style: TextStyle(decoration: list[i]['done'] == true ? TextDecoration.lineThrough : null)),
    trailing: IconButton(onPressed: () => _remove(list, i),
      icon: const Icon(Icons.more_vert_rounded)),
  );

  Widget _link(IconData icon, String label, VoidCallback onTap) => ListTile(
    contentPadding: EdgeInsets.zero, dense: true, leading: Icon(icon, color: sage),
    title: Text(label), trailing: const Icon(Icons.chevron_right), onTap: onTap);

  bool _same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  String _weekday(DateTime d) => const ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'][d.weekday - 1];
  String _taskDayLabel(Map<String, dynamic> task) {
    final day = DateTime.tryParse(task['day'] as String? ?? '');
    if (day == null) return 'Any day this week';
    return '${_shortDay(day)} · ${_month(day.month)} ${day.day}';
  }
  String _shortDay(DateTime d) => const ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][d.weekday - 1];
  String _month(int m) => const ['January','February','March','April','May','June','July','August','September','October','November','December'][m - 1];
}

