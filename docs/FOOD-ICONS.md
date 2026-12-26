# Food icons (G5)

Every food in the "Add food" grid and the icon it now shows. Regional foods come from `Paya/FoodIcons.swift` (`FoodIcon.byID`, one per food); world foods carry their emoji in their data row (`CommonFoodsData.swift` / `ExtraFoodsData.swift`).

- Regional foods: 88 (31 AZ, 29 TR, 28 RU). All 88 have their own icon; 0 use the category fallback.
- World foods: 373, each with its own emoji in its row.
- Only the region of the phone language shows under the "Yerli" (Local) tab; AZ is the default.
- No emoji exists for some foods, so a near look is used: pomegranate 🔴, fig / plum / beetroot 🟣, dates 🟤, persimmon 🟠, tofu / tempeh 🫘, buckwheat / oats / bulgur 🥣.
- The tile splits a name like "Yağsız mal əti (qaynadılmış/qril)" into the name and a smaller note line ("qaynadılmış/qril"), so nothing is cut with "…". The shared strings file says "Küküdən (göyərtili omlet)" for Kükü; the tile shows "Kükü" (the xcstrings value itself still needs fixing).

## World foods changed in G5

tofu, tempeh 🧈→🫘 · squid 🐟→🦑 · duck (roasted with skin) 🍗→🦆 · yogurt, Greek yogurt (2), fruit yogurt, skyr, qatıq 🥛→🥣 · cottage cheese 🧀→🥣 · süzmə, sour cream, qaymaq 🥛→🫙 · condensed milk 🥛→🥫 · walnuts, hazelnuts 🥜→🌰 · sunflower oil 🫒→🌻 · pomegranate seeds 🍎→🔴 · jam 🍓→🍯 · grape-leaf and cabbage dolma 🥗→🥟 · stuffed eggplant dolma 🥗→🍆 · düşbərə 🍲→🥟 · dovğa 🍲→🥣

## Regional foods

| Region | id | Name | Local name | Azerbaijani (app) | Icon |
|---|---|---|---|---|---|
| AZ | `az_chicken_breast` | Grilled Chicken Breast | Toyuq filesi | Qril toyuq döşü | 🍗 |
| AZ | `az_beef_lean` | Lean Beef (boiled/grilled) | Mal əti | Yağsız mal əti (qaynadılmış/qril) | 🥩 |
| AZ | `az_lamb_kebab` | Lamb Kebab (lean) | Tikə kabab | Quzu kababı (yağsız) | 🍢 |
| AZ | `az_lule_chicken` | Chicken Lula Kebab | Toyuq lüləsi | Toyuq lülə kabab | 🍢 |
| AZ | `az_fish_kutum` | Caspian Fish (grilled) | Kütüm balığı | Xəzər balığı (qril) | 🐟 |
| AZ | `az_eggs` | Boiled Eggs | Yumurta | Qaynadılmış yumurta | 🥚 |
| AZ | `az_kuku` | Kükü (herb omelette) | Kükü | Küküdən (göyərtili omlet) | 🍳 |
| AZ | `az_suzme` | Süzmə (strained yogurt) | Süzmə | Süzmə | 🫙 |
| AZ | `az_qatiq` | Qatıq (plain yogurt) | Qatıq | Qatıq | 🥣 |
| AZ | `az_ayran` | Ayran | Ayran | Ayran | 🥛 |
| AZ | `az_motal` | Motal Cheese | Motal pendiri | Motal pendiri | 🧀 |
| AZ | `az_white_cheese` | White Cheese (brynza) | Ağ pendir | Ağ pendir (brınza) | 🧀 |
| AZ | `az_cottage` | Cottage Cheese | Kəsmik | Kəsmik | 🥣 |
| AZ | `az_plov_rice` | Plain Rice (plov base) | Düyü | Sadə düyü (plov üçün) | 🍚 |
| AZ | `az_buckwheat` | Buckwheat | Qarabaşaq | Qarabaşaq | 🥣 |
| AZ | `az_lavash` | Lavash (thin bread) | Lavaş | Lavaş (nazik çörək) | 🫓 |
| AZ | `az_tandir` | Tandir Bread | Təndir çörəyi | Təndir çörəyi | 🍞 |
| AZ | `az_oats` | Oatmeal (cooked) | Yulaf sıyığı | Yulaf sıyığı (bişmiş) | 🥣 |
| AZ | `az_choban` | Choban Salad | Çoban salatı | Çoban salatı | 🥗 |
| AZ | `az_greens` | Fresh Herbs Plate | Göyərti | Göyərti boşqabı | 🌿 |
| AZ | `az_grilled_veg` | Grilled Vegetables (mangal) | Manqal tərəvəzi | Qril tərəvəz (mangal) | 🫑 |
| AZ | `az_badimjan` | Eggplant Rolls (light) | Badımcan dolması | Badımcan bükməsi (yüngül) | 🍆 |
| AZ | `az_pomegranate` | Pomegranate | Nar | Nar | 🔴 |
| AZ | `az_walnuts` | Walnuts | Qoz | Qoz | 🌰 |
| AZ | `az_hazelnuts` | Hazelnuts | Fındıq | Fındıq | 🌰 |
| AZ | `az_dried_apricot` | Dried Apricots | Qurudulmuş ərik | Qurudulmuş ərik | 🍑 |
| AZ | `az_apple` | Apple | Alma | Alma | 🍎 |
| AZ | `az_feijoa` | Feijoa | Feyxoa | Feyxoa | 🥝 |
| AZ | `az_merci` | Lentil Soup | Mərci şorbası | Mərci şorbası | 🍲 |
| AZ | `az_dovga` | Dovga (yogurt herb soup) | Dovğa | Dovğa (qatıqlı göyərti şorbası) | 🥣 |
| AZ | `az_chicken_soup` | Chicken Broth Soup | Toyuq şorbası | Toyuq bulyonu şorbası | 🍲 |
| TR | `tr_chicken_breast` | Grilled Chicken Breast | Izgara tavuk göğsü | Qril toyuq döşü | 🍗 |
| TR | `tr_kofte` | Grilled Köfte | Izgara köfte | Qril köfte | 🧆 |
| TR | `tr_adana` | Adana Kebab | Adana kebabı | Adana kebabı | 🍢 |
| TR | `tr_fish_sea_bass` | Grilled Sea Bass | Izgara levrek | Qril levrek | 🐟 |
| TR | `tr_eggs` | Boiled Eggs | Haşlanmış yumurta | Qaynadılmış yumurta | 🥚 |
| TR | `tr_kuru_fasulye` | White Bean Stew | Kuru fasulye | Lobya güveci | 🫘 |
| TR | `tr_yogurt` | Plain Yogurt | Yoğurt | Sadə qatıq | 🥣 |
| TR | `tr_ayran` | Ayran | Ayran | Ayran | 🥛 |
| TR | `tr_beyaz_peynir` | White Cheese (Feta-style) | Beyaz peynir | Ağ pendir (fetaya bənzər) | 🧀 |
| TR | `tr_kasar` | Kaşar Cheese | Kaşar peyniri | Kaşar pendiri | 🧀 |
| TR | `tr_lor` | Lor Cheese (low-fat) | Lor peyniri | Lor pendiri (az yağlı) | 🧀 |
| TR | `tr_bulgur` | Bulgur Pilav | Bulgur pilavı | Bulqur plov | 🥣 |
| TR | `tr_pilav` | Rice Pilaf | Pirinç pilavı | Düyü plov | 🍚 |
| TR | `tr_ekmek` | Whole Wheat Bread | Tam buğday ekmeği | Bütöv buğda çörəyi | 🍞 |
| TR | `tr_simit` | Simit (sesame ring) | Simit | Simit (küncütlü halqa) | 🥯 |
| TR | `tr_gozleme` | Gözleme (spinach) | Ispanaklı gözleme | Gözleme (ispanaqlı) | 🫓 |
| TR | `tr_coban` | Shepherd's Salad | Çoban salatası | Çoban salatı | 🥗 |
| TR | `tr_zeytinyagli` | Green Beans (olive oil) | Zeytinyağlı fasulye | Yaşıl lobya (zeytun yağlı) | 🫛 |
| TR | `tr_mercimek_cig` | Lentil Bulgur Balls | Mercimek köftesi | Mərcimək-bulqur köftəsi | 🧆 |
| TR | `tr_menemen` | Menemen (eggs & peppers) | Menemen | Menemen (yumurta və bibər) | 🍳 |
| TR | `tr_sucuklu_yumurta` | Sucuk & Eggs | Sucuklu yumurta | Sucuk və yumurta | 🍳 |
| TR | `tr_acma` | Açma (soft roll) | Açma | Açma (yumşaq bulka) | 🥐 |
| TR | `tr_fig` | Fresh Fig | Taze incir | Təzə əncir | 🟣 |
| TR | `tr_cherry` | Cherries | Kiraz | Albalı | 🍒 |
| TR | `tr_pistachios` | Pistachios (Antep) | Antep fıstığı | Pistə (Antep) | 🥜 |
| TR | `tr_dried_mulberry` | Dried Mulberries | Dut kurusu | Qurudulmuş tut | 🫐 |
| TR | `tr_mercimek` | Red Lentil Soup | Mercimek çorbası | Qırmızı mərci şorbası | 🍲 |
| TR | `tr_tarhana` | Tarhana Soup | Tarhana çorbası | Tarhana şorbası | 🍲 |
| TR | `tr_iskembe` | Tripe Soup | İşkembe çorbası | İşkənbə şorbası | 🍲 |
| RU | `ru_chicken_breast` | Chicken Breast (boiled) | Куриная грудка | Toyuq döşü (qaynadılmış) | 🍗 |
| RU | `ru_beef_stew` | Beef Stew | Тушёная говядина | Mal ətindən güveç | 🥘 |
| RU | `ru_pelmeni` | Pelmeni (meat dumplings) | Пельмени | Pelmeni (ətli xəmir) | 🥟 |
| RU | `ru_salmon` | Baked Salmon | Запечённый лосось | Sobada qızılbalıq | 🐟 |
| RU | `ru_eggs` | Boiled Eggs | Варёные яйца | Qaynadılmış yumurta | 🥚 |
| RU | `ru_kotlety` | Cutlets (chicken) | Куриные котлеты | Kotlet (toyuq) | 🍗 |
| RU | `ru_tvorog` | Tvorog (cottage cheese) | Творог 5% | Tvorog (kəsmik) | 🥣 |
| RU | `ru_kefir` | Kefir 1% | Кефир 1% | Kefir 1% | 🥛 |
| RU | `ru_ryazhenka` | Ryazhenka (baked milk) | Ряженка | Ryajenka (bişmiş süd) | 🥛 |
| RU | `ru_smetana` | Smetana (sour cream) 15% | Сметана 15% | Xama 15% | 🫙 |
| RU | `ru_adygeysky` | Adyghe Cheese | Адыгейский сыр | Adıgey pendiri | 🧀 |
| RU | `ru_buckwheat` | Buckwheat (cooked) | Гречневая каша | Qarabaşaq (bişmiş) | 🥣 |
| RU | `ru_ovsyanka` | Oatmeal (cooked) | Овсяная каша | Yulaf sıyığı (bişmiş) | 🥣 |
| RU | `ru_black_bread` | Dark Rye Bread | Чёрный хлеб | Tünd çovdar çörəyi | 🍞 |
| RU | `ru_rice` | Rice (cooked) | Рис отварной | Düyü (bişmiş) | 🍚 |
| RU | `ru_blini` | Blini (thin pancakes) | Блины | Blinçik (nazik pancake) | 🥞 |
| RU | `ru_vinegret` | Vinegret (beet salad) | Винегрет | Vinegret (çuğundur salatı) | 🥗 |
| RU | `ru_olivye` | Olivye Salad | Оливье | Olivye salatı | 🥗 |
| RU | `ru_svekolnik` | Fresh Vegetables Plate | Овощная нарезка | Təzə tərəvəz boşqabı | 🥒 |
| RU | `ru_kapusta` | Sauerkraut | Квашеная капуста | Turş kələm | 🥬 |
| RU | `ru_apple` | Apple | Яблоко | Alma | 🍎 |
| RU | `ru_berries` | Mixed Berries | Ягоды (смесь) | Qarışıq giləmeyvə | 🫐 |
| RU | `ru_sunflower_seeds` | Sunflower Seeds | Семечки | Günəbaxan toxumu | 🌻 |
| RU | `ru_cedar_nuts` | Pine Nuts | Кедровые орехи | Sidr qozu | 🌰 |
| RU | `ru_borsch` | Borscht | Борщ | Borş | 🍲 |
| RU | `ru_shchi` | Shchi (cabbage soup) | Щи | Şi (kələm şorbası) | 🍲 |
| RU | `ru_solyanka` | Solyanka (mixed meat soup) | Солянка | Solyanka (qarışıq ət şorbası) | 🍲 |
| RU | `ru_ukha` | Ukha (fish soup) | Уха | Uxa (balıq şorbası) | 🍲 |

## World foods

| Category | id | Name | Azerbaijani (app) | Icon |
|---|---|---|---|---|
| Protein | `egg_boiled` | Egg, boiled | Yumurta, bişmiş | 🥚 |
| Protein | `egg_fried` | Egg, fried | Yumurta, qızardılmış | 🍳 |
| Protein | `egg_scrambled` | Egg, scrambled | Yumurta, qayğanaq | 🍳 |
| Protein | `egg_white` | Egg white | Yumurta ağı | 🥚 |
| Protein | `egg_yolk` | Egg yolk | Yumurta sarısı | 🥚 |
| Protein | `egg_quail` | Quail egg | Bildirçin yumurtası | 🥚 |
| Protein | `chicken_breast` | Chicken breast, cooked | Toyuq döşü, bişmiş | 🍗 |
| Protein | `chicken_breast_raw` | Chicken breast, raw | Toyuq döşü, çiy | 🍗 |
| Protein | `chicken_thigh` | Chicken thigh, cooked | Toyuq budu, bişmiş | 🍗 |
| Protein | `chicken_roast_skin` | Chicken, roasted with skin | Toyuq, dərili qovrulmuş | 🍗 |
| Protein | `chicken_liver` | Chicken liver, cooked | Toyuq ciyəri, bişmiş | 🍗 |
| Protein | `turkey_breast` | Turkey breast, cooked | Hind döşü, bişmiş | 🦃 |
| Protein | `beef_ground` | Ground beef 85%, cooked | Mal qiyməsi 85%, bişmiş | 🥩 |
| Protein | `beef_steak` | Beef steak, cooked | Mal bifşteksi, bişmiş | 🥩 |
| Protein | `lamb` | Lamb, cooked | Quzu əti, bişmiş | 🍖 |
| Protein | `pork` | Pork chop, cooked | Donuz kotleti, bişmiş | 🍖 |
| Protein | `bacon` | Bacon, cooked | Bekon, bişmiş | 🥓 |
| Protein | `ham` | Ham, sliced | Vetçina, dilimlənmiş | 🍖 |
| Protein | `sausage` | Sausage, pork, cooked | Sosis, donuz, bişmiş | 🌭 |
| Protein | `salami` | Salami | Salami | 🍖 |
| Protein | `hotdog` | Hot dog | Hot-doq | 🌭 |
| Protein | `jerky` | Beef jerky | Qurudulmuş mal əti | 🥓 |
| Protein | `tuna_water` | Tuna, canned in water | Tuna, suda konserv | 🐟 |
| Protein | `tuna_oil` | Tuna, canned in oil | Tuna, yağda konserv | 🐟 |
| Protein | `salmon` | Salmon, cooked | Qızılbalıq, bişmiş | 🐟 |
| Protein | `salmon_raw` | Salmon, raw | Qızılbalıq, çiy | 🐟 |
| Protein | `salmon_smoked` | Salmon, smoked | Qızılbalıq, hisə verilmiş | 🐟 |
| Protein | `cod` | Cod, cooked | Treska, bişmiş | 🐟 |
| Protein | `tilapia` | Tilapia, cooked | Tilapiya, bişmiş | 🐟 |
| Protein | `trout` | Trout, cooked | Alabalıq, bişmiş | 🐟 |
| Protein | `carp` | Carp, cooked | Sazan, bişmiş | 🐟 |
| Protein | `sardines` | Sardines, canned in oil | Sardina, yağda konserv | 🐟 |
| Protein | `mackerel` | Mackerel, cooked | Skumbriya, bişmiş | 🐟 |
| Protein | `shrimp` | Shrimp, cooked | Krevet, bişmiş | 🍤 |
| Protein | `caviar` | Caviar | İkra | 🐟 |
| Protein | `tofu` | Tofu, firm | Tofu, bərk | 🫘 |
| Protein | `tempeh` | Tempeh | Tempeh | 🫘 |
| Protein | `whey` | Whey protein powder | Zülal tozu (sirvotka) | 🥤 |
| Protein | `protein_bar` | Protein bar | Protein batonu | 🍫 |
| Dairy | `milk_whole` | Milk, whole | Süd, yağlı | 🥛 |
| Dairy | `milk_2` | Milk, 2% | Süd, 2% | 🥛 |
| Dairy | `milk_skim` | Milk, skim | Süd, yağsız | 🥛 |
| Dairy | `soy_milk` | Soy milk, unsweetened | Soya südü, şəkərsiz | 🥛 |
| Dairy | `almond_milk` | Almond milk, unsweetened | Badam südü, şəkərsiz | 🥛 |
| Dairy | `oat_milk` | Oat milk | Yulaf südü | 🥛 |
| Dairy | `yogurt_whole` | Yogurt, plain | Yoqurt, sadə | 🥣 |
| Dairy | `yogurt_greek` | Greek yogurt, nonfat | Yunan yoqurtu, yağsız | 🥣 |
| Dairy | `yogurt_greek_whole` | Greek yogurt, whole | Yunan yoqurtu, yağlı | 🥣 |
| Dairy | `kefir` | Kefir | Kefir | 🥛 |
| Dairy | `ayran` | Ayran | Ayran | 🥛 |
| Dairy | `cottage_cheese` | Cottage cheese | Kətə pendiri | 🥣 |
| Dairy | `cheddar` | Cheddar cheese | Çedar pendiri | 🧀 |
| Dairy | `mozzarella` | Mozzarella | Motsarella | 🧀 |
| Dairy | `feta` | Feta / white cheese | Feta / ağ pendir | 🧀 |
| Dairy | `parmesan` | Parmesan | Parmezan | 🧀 |
| Dairy | `cream_cheese` | Cream cheese | Krem pendir | 🧀 |
| Dairy | `ricotta` | Ricotta | Rikotta | 🧀 |
| Dairy | `halloumi` | Halloumi | Halum | 🧀 |
| Fats | `butter` | Butter | Kərə yağı | 🧈 |
| Dairy | `cream` | Heavy cream | Qaymaq (yağlı krem) | 🥛 |
| Dairy | `sour_cream` | Sour cream | Xama | 🫙 |
| Dairy | `cond_milk` | Condensed milk | Qatılaşdırılmış süd | 🥫 |
| Sweets | `ice_cream` | Ice cream, vanilla | Dondurma, vanilli | 🍨 |
| Grains | `rice_white` | White rice, cooked | Ağ düyü, bişmiş | 🍚 |
| Grains | `rice_brown` | Brown rice, cooked | Qəhvəyi düyü, bişmiş | 🍚 |
| Grains | `rice_dry` | Rice, raw | Düyü, çiy | 🍚 |
| Grains | `pasta` | Pasta, cooked | Makaron, bişmiş | 🍝 |
| Grains | `pasta_whole` | Whole wheat pasta, cooked | Tam taxıl makaron, bişmiş | 🍝 |
| Grains | `pasta_dry` | Pasta, dry | Makaron, quru | 🍝 |
| Grains | `egg_noodles` | Egg noodles, cooked | Yumurtalı əriştə, bişmiş | 🍜 |
| Grains | `oats_dry` | Oats, rolled (dry) | Yulaf ezmesi (quru) | 🥣 |
| Grains | `oatmeal` | Oatmeal / porridge, cooked | Yulaf sıyığı, bişmiş | 🥣 |
| Grains | `bread_white` | White bread | Ağ çörək | 🍞 |
| Grains | `bread_whole` | Whole wheat bread | Tam taxıl çörəyi | 🍞 |
| Grains | `bread_rye` | Rye bread | Çovdar çörəyi | 🍞 |
| Grains | `baguette` | Baguette | Baget | 🥖 |
| Grains | `pita` | Pita bread | Pita çörəyi | 🫓 |
| Grains | `tortilla` | Flour tortilla | Un tortilya | 🫓 |
| Grains | `bagel` | Bagel | Beygel | 🥯 |
| Grains | `croissant` | Croissant | Kruassan | 🥐 |
| Grains | `quinoa` | Quinoa, cooked | Kinoa, bişmiş | 🥣 |
| Grains | `bulgur` | Bulgur, cooked | Bulqur, bişmiş | 🥣 |
| Grains | `couscous` | Couscous, cooked | Kuskus, bişmiş | 🥣 |
| Grains | `buckwheat` | Buckwheat, cooked | Qarabaşaq, bişmiş | 🥣 |
| Grains | `barley` | Barley, cooked | Arpa, bişmiş | 🥣 |
| Grains | `millet` | Millet, cooked | Darı, bişmiş | 🥣 |
| Grains | `cornflakes` | Corn flakes | Qarğıdalı lopaları | 🥣 |
| Grains | `granola` | Granola | Qranola | 🥣 |
| Grains | `rice_cake` | Rice cake | Düyü çörəkciyi | 🍘 |
| Grains | `crackers` | Crackers | Krekerlər | 🍘 |
| Snacks | `pretzels` | Pretzels | Pretzel | 🥨 |
| Grains | `pancake` | Pancake | Pankek | 🥞 |
| Grains | `flour` | Wheat flour | Buğda unu | 🌾 |
| Veg | `potato_boiled` | Potato, boiled | Kartof, bişmiş | 🥔 |
| Veg | `potato_baked` | Potato, baked | Kartof, sobada | 🥔 |
| Veg | `potato_mashed` | Mashed potato | Kartof püresi | 🥔 |
| Snacks | `fries` | French fries | Kartof fri | 🍟 |
| Veg | `sweet_potato` | Sweet potato, baked | Şirin kartof, sobada | 🍠 |
| Snacks | `chips` | Potato chips | Kartof çipsi | 🥔 |
| Snacks | `popcorn` | Popcorn | Popkorn | 🍿 |
| Meals | `pizza` | Pizza, cheese | Pizza, pendirli | 🍕 |
| Meals | `burger` | Hamburger | Hamburger | 🍔 |
| Meals | `cheeseburger` | Cheeseburger | Çizburger | 🍔 |
| Meals | `nuggets` | Chicken nuggets | Toyuq naggetsi | 🍗 |
| Meals | `fried_rice` | Fried rice | Qızardılmış düyü | 🍚 |
| Meals | `mac_cheese` | Macaroni and cheese | Pendirli makaron | 🧀 |
| Meals | `falafel` | Falafel | Falafel | 🧆 |
| Meals | `sandwich_ham` | Ham and cheese sandwich | Vetçina və pendirli sendviç | 🥪 |
| Legumes | `lentils` | Lentils, cooked | Mərcimək, bişmiş | 🫘 |
| Legumes | `lentils_dry` | Lentils, dry | Mərcimək, quru | 🫘 |
| Legumes | `chickpeas` | Chickpeas, cooked | Noxud, bişmiş | 🫘 |
| Legumes | `chickpeas_dry` | Chickpeas, dry | Noxud, quru | 🫘 |
| Legumes | `black_beans` | Black beans, cooked | Qara lobya, bişmiş | 🫘 |
| Legumes | `kidney_beans` | Kidney beans, cooked | Qırmızı lobya, bişmiş | 🫘 |
| Legumes | `white_beans` | White beans, cooked | Ağ lobya, bişmiş | 🫘 |
| Legumes | `baked_beans` | Baked beans, canned | Bişmiş lobya, konserv | 🫘 |
| Legumes | `mung_beans` | Mung beans, cooked | Maş, bişmiş | 🫘 |
| Legumes | `edamame` | Edamame, cooked | Edamame, bişmiş | 🫘 |
| Legumes | `hummus` | Hummus | Humus | 🧆 |
| Veg | `peas` | Green peas, cooked | Yaşıl noxud, bişmiş | 🫛 |
| Nuts | `almonds` | Almonds | Badam | 🥜 |
| Nuts | `walnuts` | Walnuts | Qoz | 🌰 |
| Nuts | `hazelnuts` | Hazelnuts | Fındıq | 🌰 |
| Nuts | `cashews` | Cashews | Kaju | 🥜 |
| Nuts | `pistachios` | Pistachios | Püstə | 🥜 |
| Nuts | `peanuts` | Peanuts | Fıstıq | 🥜 |
| Nuts | `peanut_butter` | Peanut butter | Fıstıq yağı | 🥜 |
| Nuts | `trail_mix` | Trail mix | Qoz-fındıq qarışığı | 🥜 |
| Nuts | `sunflower_seeds` | Sunflower seeds | Günəbaxan toxumu | 🌻 |
| Nuts | `pumpkin_seeds` | Pumpkin seeds | Balqabaq toxumu | 🎃 |
| Nuts | `chia` | Chia seeds | Çia toxumu | 🌱 |
| Nuts | `flax` | Flax seeds | Kətan toxumu | 🌱 |
| Nuts | `tahini` | Tahini | Tahin | 🥜 |
| Sweets | `choc_spread` | Chocolate hazelnut spread | Fındıqlı şokolad pastası | 🍫 |
| Sweets | `dark_choc` | Dark chocolate | Tünd şokolad | 🍫 |
| Sweets | `milk_choc` | Milk chocolate | Südlü şokolad | 🍫 |
| Fruit | `apple` | Apple | Alma | 🍎 |
| Fruit | `banana` | Banana | Banan | 🍌 |
| Fruit | `orange` | Orange | Portağal | 🍊 |
| Fruit | `mandarin` | Mandarin / tangerine | Naringi | 🍊 |
| Fruit | `grapefruit` | Grapefruit | Qreypfrut | 🍊 |
| Fruit | `lemon` | Lemon | Limon | 🍋 |
| Fruit | `lime` | Lime | Laym | 🍋 |
| Fruit | `grapes` | Grapes | Üzüm | 🍇 |
| Fruit | `strawberries` | Strawberries | Çiyələk | 🍓 |
| Fruit | `blueberries` | Blueberries | Mavi giləmeyvə | 🫐 |
| Fruit | `raspberries` | Raspberries | Moruq | 🍓 |
| Fruit | `blackberries` | Blackberries | Böyürtkən | 🫐 |
| Fruit | `cranberries` | Cranberries | Mərsin giləmeyvəsi | 🍒 |
| Fruit | `cherries` | Cherries | Albalı | 🍒 |
| Fruit | `mulberry` | Mulberries | Tut | 🫐 |
| Fruit | `watermelon` | Watermelon | Qarpız | 🍉 |
| Fruit | `melon` | Melon | Yemiş | 🍈 |
| Fruit | `pear` | Pear | Armud | 🍐 |
| Fruit | `peach` | Peach | Şaftalı | 🍑 |
| Fruit | `nectarine` | Nectarine | Nektarin | 🍑 |
| Fruit | `apricot` | Apricot | Ərik | 🍑 |
| Fruit | `plum` | Plum | Gavalı | 🟣 |
| Fruit | `pomegranate` | Pomegranate seeds | Nar dənəsi | 🔴 |
| Fruit | `kiwi` | Kiwi | Kivi | 🥝 |
| Fruit | `mango` | Mango | Manqo | 🥭 |
| Fruit | `pineapple` | Pineapple | Ananas | 🍍 |
| Fruit | `papaya` | Papaya | Papaya | 🥭 |
| Fruit | `fig` | Fig | Əncir | 🟣 |
| Fruit | `persimmon` | Persimmon | Xurma | 🟠 |
| Fruit | `avocado` | Avocado | Avokado | 🥑 |
| Fruit | `coconut` | Coconut, raw | Hindistan cevizi, çiy | 🥥 |
| Fruit | `dates` | Dates, medjool | Xurma, medjul | 🟤 |
| Fruit | `raisins` | Raisins | Kişmiş | 🍇 |
| Fruit | `dried_apricots` | Dried apricots | Qurudulmuş ərik | 🍑 |
| Fruit | `prunes` | Prunes | Qurudulmuş gavalı | 🟣 |
| Fruit | `dried_figs` | Dried figs | Qurudulmuş əncir | 🟤 |
| Veg | `tomato` | Tomato | Pomidor | 🍅 |
| Veg | `cucumber` | Cucumber | Xiyar | 🥒 |
| Veg | `lettuce` | Lettuce, romaine | Kahı, romen | 🥬 |
| Veg | `carrot` | Carrot | Yerkökü | 🥕 |
| Veg | `onion` | Onion | Soğan | 🧅 |
| Veg | `bell_pepper` | Bell pepper, red | Bolqar bibəri, qırmızı | 🫑 |
| Veg | `green_pepper` | Green pepper | Yaşıl bibər | 🫑 |
| Veg | `broccoli` | Broccoli, cooked | Brokkoli, bişmiş | 🥦 |
| Veg | `cauliflower` | Cauliflower | Gül kələm | 🥦 |
| Veg | `cabbage` | Cabbage | Kələm | 🥬 |
| Veg | `red_cabbage` | Red cabbage | Qırmızı kələm | 🥬 |
| Veg | `spinach` | Spinach | İspanaq | 🥬 |
| Veg | `kale` | Kale | Kələm (kale) | 🥬 |
| Veg | `zucchini` | Zucchini | Kabaçka | 🥒 |
| Veg | `eggplant` | Eggplant, cooked | Badımcan, bişmiş | 🍆 |
| Veg | `mushrooms` | Mushrooms | Göbələk | 🍄 |
| Veg | `green_beans` | Green beans, cooked | Yaşıl lobya, bişmiş | 🫛 |
| Veg | `corn` | Sweet corn, cooked | Qarğıdalı, bişmiş | 🌽 |
| Veg | `beetroot` | Beetroot, cooked | Çuğundur, bişmiş | 🟣 |
| Veg | `celery` | Celery | Kərəviz | 🥬 |
| Veg | `garlic` | Garlic | Sarımsaq | 🧄 |
| Veg | `pumpkin` | Pumpkin, cooked | Boranı (balqabaq), bişmiş | 🎃 |
| Veg | `asparagus` | Asparagus, cooked | Qulançar, bişmiş | 🥬 |
| Veg | `radish` | Radish | Turp | 🥬 |
| Veg | `leek` | Leek | Pırasa | 🥬 |
| Veg | `okra` | Okra, cooked | Bamya, bişmiş | 🥬 |
| Veg | `brussels` | Brussels sprouts, cooked | Brüssel kələmi, bişmiş | 🥦 |
| Veg | `artichoke` | Artichoke, cooked | Artişok, bişmiş | 🥬 |
| Veg | `spinach_cooked` | Spinach, cooked | Ispanaq, bişmiş | 🥬 |
| Veg | `olives` | Olives | Zeytun | 🫒 |
| Veg | `pickles` | Pickled cucumber | Turşu xiyar | 🥒 |
| Veg | `sauerkraut` | Sauerkraut | Turş kələm | 🥬 |
| Veg | `parsley` | Parsley | Cəfəri | 🌿 |
| Fats | `guacamole` | Guacamole | Quakamole | 🥑 |
| Fats | `salsa` | Salsa | Salsa | 🍅 |
| Fats | `olive_oil` | Olive oil | Zeytun yağı | 🫒 |
| Fats | `mayo` | Mayonnaise | Mayonez | 🥫 |
| Fats | `ketchup` | Ketchup | Ketçup | 🍅 |
| Fats | `mustard` | Mustard | Xardal | 🥫 |
| Fats | `soy_sauce` | Soy sauce | Soya sousu | 🥫 |
| Fats | `tomato_paste` | Tomato paste | Pomidor pastası | 🍅 |
| Fats | `pasta_sauce` | Pasta sauce | Makaron sousu | 🍅 |
| Sweets | `honey` | Honey | Bal | 🍯 |
| Sweets | `jam` | Jam | Mürəbbə | 🍯 |
| Sweets | `sugar` | Sugar | Şəkər | 🍬 |
| Sweets | `cookie` | Chocolate chip cookie | Şokolad parçalı peçenye | 🍪 |
| Sweets | `cake` | Cake with frosting | Krem örtüklü tort | 🍰 |
| Sweets | `cheesecake` | Cheesecake | Çizkeyk | 🍰 |
| Sweets | `apple_pie` | Apple pie | Alma piroqu | 🥧 |
| Sweets | `donut` | Donut, glazed | Donat, qlazurlu | 🍩 |
| Sweets | `muffin` | Muffin | Maffin | 🧁 |
| Sweets | `baklava` | Baklava | Paxlava | 🍯 |
| Sweets | `marshmallow` | Marshmallow | Marşmelou | 🍬 |
| Drinks | `water` | Water | Su | 💧 |
| Drinks | `coffee` | Coffee, black | Qəhvə, qara | ☕ |
| Drinks | `latte` | Latte | Latte | ☕ |
| Drinks | `cappuccino` | Cappuccino | Kapuçino | ☕ |
| Drinks | `tea` | Tea, unsweetened | Çay, şəkərsiz | 🍵 |
| Drinks | `orange_juice` | Orange juice | Portağal şirəsi | 🧃 |
| Drinks | `apple_juice` | Apple juice | Alma şirəsi | 🧃 |
| Drinks | `cola` | Cola | Kola | 🥤 |
| Drinks | `energy_drink` | Energy drink | Enerji içkisi | 🥤 |
| Drinks | `coconut_water` | Coconut water | Hindistan cevizi suyu | 🥥 |
| Drinks | `choc_milk` | Chocolate milk | Şokoladlı süd | 🥛 |
| Drinks | `beer` | Beer | Pivə | 🍺 |
| Drinks | `wine_red` | Red wine | Qırmızı şərab | 🍷 |
| Drinks | `wine_white` | White wine | Ağ şərab | 🥂 |
| Drinks | `spirits` | Vodka / whisky / spirits | Araq / viski / spirtli içki | 🥃 |
| Protein | `duck` | Duck, roasted | Ördək, qovrulmuş | 🦆 |
| Protein | `beef_liver` | Beef liver, cooked | Mal ciyəri, bişmiş | 🥩 |
| Protein | `crab` | Crab, cooked | Xərçəng, bişmiş | 🦀 |
| Protein | `mussels` | Mussels, cooked | Midiya, bişmiş | 🦪 |
| Protein | `octopus` | Octopus, cooked | Ahtapot, bişmiş | 🐙 |
| Protein | `chicken_wings` | Chicken wings, roasted | Toyuq qanadı, qovrulmuş | 🍗 |
| Dairy | `goat_cheese` | Goat cheese, soft | Keçi pendiri, yumşaq | 🧀 |
| Dairy | `swiss` | Swiss cheese | İsveçrə pendiri | 🧀 |
| Dairy | `fruit_yogurt` | Fruit yogurt | Meyvəli yoqurt | 🥣 |
| Dairy | `skyr` | Skyr | Skyr | 🥣 |
| Grains | `polenta` | Polenta, cooked | Polenta, bişmiş | 🌽 |
| Grains | `rice_noodles` | Rice noodles, cooked | Düyü əriştəsi, bişmiş | 🍜 |
| Grains | `corn_tortilla` | Corn tortilla | Qarğıdalı tortilyası | 🫓 |
| Veg | `mixed_veg` | Mixed vegetables, cooked | Qarışıq tərəvəz, bişmiş | 🥦 |
| Veg | `ginger` | Ginger | Zəncəfil | 🫚 |
| Veg | `chili` | Chili pepper | Acı bibər | 🌶️ |
| Fruit | `applesauce` | Applesauce, unsweetened | Alma püresi, şəkərsiz | 🍎 |
| Fruit | `lychee` | Lychee | Liçi | 🍈 |
| Fruit | `quince` | Quince | Heyva | 🍐 |
| Fruit | `feijoa` | Feijoa | Feyxoa | 🥝 |
| Drinks | `lemonade` | Lemonade | Limonad | 🍋 |
| Drinks | `sports_drink` | Sports drink | İdman içkisi | 🥤 |
| Drinks | `diet_soda` | Diet soda / zero cola | Diyet qazlı içki / zero kola | 🥤 |
| Drinks | `tomato_juice` | Tomato juice | Pomidor şirəsi | 🍅 |
| Drinks | `pom_juice` | Pomegranate juice | Nar şirəsi | 🧃 |
| Drinks | `carrot_juice` | Carrot juice | Yerkökü şirəsi | 🧃 |
| Drinks | `grape_juice` | Grape juice | Üzüm şirəsi | 🧃 |
| Fats | `margarine` | Margarine | Marqarin | 🧈 |
| Fats | `coconut_oil` | Coconut oil | Hindistan cevizi yağı | 🥥 |
| Protein | `chicken_thigh_skinless` | Chicken thigh, skinless, cooked | Toyuq budu, dərisiz, bişmiş | 🍗 |
| Protein | `chicken_drumstick` | Chicken drumstick, with skin, cooked | Toyuq baldırı, dərili, bişmiş | 🍗 |
| Protein | `chicken_drumstick_skinless` | Chicken drumstick, skinless, cooked | Toyuq baldırı, dərisiz, bişmiş | 🍗 |
| Protein | `chicken_wing_cooked` | Chicken wing, with skin, cooked | Toyuq qanadı, dərili, bişmiş | 🍗 |
| Protein | `chicken_breast_skin` | Chicken breast, roasted with skin | Toyuq döşü, dərili qovrulmuş | 🍗 |
| Protein | `chicken_heart` | Chicken heart, cooked | Toyuq ürəyi, bişmiş | 🍗 |
| Protein | `chicken_gizzard` | Chicken gizzard, cooked | Toyuq mədəsi, bişmiş | 🍗 |
| Protein | `chicken_mince` | Ground chicken, cooked | Toyuq qiyməsi, bişmiş | 🍗 |
| Protein | `chicken_tenderloin` | Chicken tenderloin, cooked | Toyuq fileto, bişmiş | 🍗 |
| Protein | `turkey_ground` | Ground turkey, cooked | Hind qiyməsi, bişmiş | 🦃 |
| Protein | `turkey_thigh` | Turkey thigh, cooked | Hind budu, bişmiş | 🦃 |
| Protein | `duck_roast` | Duck, roasted with skin | Ördək, dərili qovrulmuş | 🦆 |
| Protein | `goose_roast` | Goose, roasted | Qaz, qovrulmuş | 🍗 |
| Protein | `rabbit` | Rabbit, cooked | Dovşan əti, bişmiş | 🍖 |
| Protein | `beef_ribeye` | Beef ribeye steak, cooked | Mal rib-ay bifşteksi, bişmiş | 🥩 |
| Protein | `beef_heart` | Beef heart, cooked | Mal ürəyi, bişmiş | 🥩 |
| Protein | `beef_tongue` | Beef tongue, cooked | Mal dili, bişmiş | 🥩 |
| Protein | `beef_kidney` | Beef kidney, cooked | Mal böyrəyi, bişmiş | 🥩 |
| Protein | `veal` | Veal, cooked | Dana əti, bişmiş | 🥩 |
| Protein | `lamb_chop` | Lamb chop, cooked | Quzu kotleti, bişmiş | 🍖 |
| Protein | `lamb_liver` | Lamb liver, cooked | Quzu ciyəri, bişmiş | 🍖 |
| Protein | `sea_bass` | Sea bass, cooked | Levrek, bişmiş | 🐟 |
| Protein | `herring` | Herring, cooked | Siyənək, bişmiş | 🐟 |
| Protein | `anchovy` | Anchovy, canned | Hamsı, konserv | 🐟 |
| Protein | `sturgeon` | Sturgeon, cooked | Nərə balığı, bişmiş | 🐟 |
| Protein | `zander` | Pike-perch (zander), cooked | Süd balığı (sudak), bişmiş | 🐟 |
| Protein | `squid` | Squid, cooked | Kalmar, bişmiş | 🦑 |
| Protein | `crab_sticks` | Crab sticks (surimi) | Xərçəng çubuqları (surimi) | 🦀 |
| Grains | `rice_basmati` | Basmati rice, cooked | Basmati düyüsü, bişmiş | 🍚 |
| Grains | `rice_jasmine` | Jasmine rice, cooked | Yasəmən düyüsü, bişmiş | 🍚 |
| Grains | `rice_black` | Black rice, cooked | Qara düyü, bişmiş | 🍚 |
| Grains | `rice_wild` | Wild rice, cooked | Vəhşi düyü, bişmiş | 🍚 |
| Grains | `rice_red` | Red rice, cooked | Qırmızı düyü, bişmiş | 🍚 |
| Legumes | `split_peas` | Split peas, cooked | Bölünmüş noxud, bişmiş | 🫛 |
| Legumes | `fava_beans` | Fava beans, cooked | Paxla, bişmiş | 🫘 |
| Legumes | `black_eyed_peas` | Black-eyed peas, cooked | Qaragöz lobya, bişmiş | 🫘 |
| Meals | `lentil_soup` | Lentil soup | Mərcimək şorbası | 🍲 |
| Meals | `chicken_soup` | Chicken soup | Toyuq şorbası | 🍲 |
| Meals | `tomato_soup` | Tomato soup | Pomidor şorbası | 🍲 |
| Meals | `shawarma` | Shawarma / doner wrap | Şaurma / donər dürməyi | 🌯 |
| Veg | `dill` | Dill, fresh | Şüyüd, təzə | 🌿 |
| Veg | `cilantro` | Cilantro (coriander), fresh | Keşniş, təzə | 🌿 |
| Veg | `mint` | Mint, fresh | Nanə, təzə | 🌿 |
| Veg | `basil` | Basil, fresh | Reyhan, təzə | 🌿 |
| Veg | `spring_onion` | Spring onion (scallion) | Yaşıl soğan | 🧅 |
| Veg | `turnip` | Turnip, cooked | Şalğam, bişmiş | 🥔 |
| Veg | `kohlrabi` | Kohlrabi | Kələm-şalğam | 🥬 |
| Veg | `chard` | Swiss chard, cooked | Çuğundur yarpağı (səlmə), bişmiş | 🥬 |
| Veg | `sorrel` | Sorrel (turşəng) | Turşəng | 🥬 |
| Veg | `kimchi` | Kimchi | Kimçi | 🥬 |
| Veg | `sun_dried_tomato` | Sun-dried tomatoes | Günəşdə qurudulmuş pomidor | 🍅 |
| Fruit | `cornelian_cherry` | Cornelian cherry (zoğal) | Zoğal | 🍒 |
| Fruit | `cherry_plum` | Cherry plum (alça) | Alça | 🍑 |
| Fruit | `sour_cherry` | Sour cherry (vişnə) | Vişnə | 🍒 |
| Fruit | `blackcurrant` | Blackcurrant | Qara qarağat | 🫐 |
| Fruit | `gooseberry` | Gooseberry | Motal (qarağat-üzüm) | 🫐 |
| Fruit | `pomelo` | Pomelo | Pomelo | 🍊 |
| Fruit | `dried_apple` | Dried apple | Qurudulmuş alma | 🍎 |
| Fats | `sunflower_oil` | Sunflower oil | Günəbaxan yağı | 🌻 |
| Fats | `ghee` | Ghee / clarified butter | Ərinmiş kərə yağı | 🧈 |
| Fats | `vinegar` | Vinegar | Sirkə | 🍶 |
| Fats | `black_pepper` | Black pepper | Qara istiot | 🧂 |
| Fats | `cinnamon` | Cinnamon | Darçın | 🧂 |
| Sweets | `cocoa_powder` | Cocoa powder | Kakao tozu | 🍫 |
| Grains | `corn_starch` | Corn starch | Qarğıdalı nişastası | 🥣 |
| Sweets | `maple_syrup` | Maple syrup | Ağcaqayın şərbəti | 🍯 |
| Drinks | `coconut_milk` | Coconut milk, canned | Hindistan cevizi südü, konserv | 🥥 |
| Sweets | `turkish_delight` | Turkish delight (lokum) | Lokum | 🍬 |
| Sweets | `halva_tahini` | Halva (tahini) | Halva (tahin) | 🍬 |
| Drinks | `tea_sugar` | Tea with sugar (about 1 cube per glass) | Şəkərli çay (stəkana ~1 kub) | 🍵 |
| Drinks | `tea_2cubes` | Tea with 2 sugar cubes | Çay, 2 kub şəkərlə | 🍵 |
| Drinks | `kompot` | Fruit compote (kompot) | Kompot | 🧃 |
| Drinks | `kvass` | Kvass | Kvas | 🥤 |
| Dairy | `qatiq` | Qatıq (sour yogurt) | Qatıq | 🥣 |
| Dairy | `suzme` | Süzmə (strained yogurt / labneh) | Süzmə | 🫙 |
| Dairy | `lor_cheese` | Lor (curd cheese) | Lor | 🧀 |
| Dairy | `brynza` | Brynza (brined cheese) | Brinza (duzlu pendir) | 🧀 |
| Dairy | `kashar` | Kashar cheese | Kaşar pendiri | 🧀 |
| Dairy | `kaymak` | Qaymaq (clotted cream) | Qaymaq | 🫙 |
| Meals | `plov_lamb` | Plov with lamb (typical) | Quzu əti ilə plov (tipik) | 🍚 |
| Meals | `plov_chicken` | Plov with chicken (typical) | Toyuqlu plov (tipik) | 🍚 |
| Meals | `dolma_grape` | Dolma, grape leaves with meat (typical) | Yarpaq dolması, ətli (tipik) | 🥟 |
| Meals | `dolma_cabbage` | Dolma, cabbage rolls (typical) | Kələm dolması (tipik) | 🥟 |
| Meals | `dolma_eggplant` | Dolma, stuffed eggplant/pepper/tomato (typical) | Badımcan/bibər/pomidor dolması (tipik) | 🍆 |
| Meals | `lula_kebab` | Lula kebab | Lülə kabab | 🍢 |
| Meals | `tika_kebab` | Lamb kebab (tikə), grilled | Quzu kababı (tikə), qrilldə | 🍢 |
| Meals | `chicken_kebab` | Chicken kebab, grilled | Toyuq kababı, qrilldə | 🍢 |
| Meals | `tabaka` | Chicken tabaka (pan-fried) | Toyuq tabaka | 🍗 |
| Meals | `qutab_meat` | Qutab with meat | Ətli qutab | 🫓 |
| Meals | `qutab_greens` | Qutab with greens | Göyərtili qutab | 🫓 |
| Meals | `dushbara` | Düşbərə (small dumplings in broth) | Düşbərə | 🥟 |
| Meals | `piti` | Piti (lamb stew in clay pot) | Piti | 🍲 |
| Meals | `kuku` | Kükü (herb omelette) | Küküdən (göyərtili omlet) | 🍳 |
| Meals | `dovga` | Dovğa (yogurt herb soup) | Dovğa | 🥣 |
| Meals | `bozbash` | Bozbaş (lamb and chickpea soup) | Bozbaş | 🍲 |
| Meals | `eggplant_salad` | Eggplant salad (badımcan salatı) | Badımcan salatı | 🍆 |
| Meals | `lavangi_chicken` | Lavangi (chicken with walnut stuffing) | Lavangi | 🍗 |
| Sweets | `shakarbura` | Şəkərbura | Şəkərbura | 🥮 |
| Sweets | `shorgogal` | Şor-qoğal | Şor-qoğal | 🥐 |
| Sweets | `qurabiye` | Qurabiyyə (butter cookie) | Qurabiyyə | 🍪 |
| Sweets | `pakhlava` | Paxlava (Azerbaijani baklava) | Paxlava | 🥮 |
| Grains | `lavash` | Lavash | Lavaş | 🫓 |
| Grains | `tandir_bread` | Tandır bread (çörək) | Tandır çörəyi | 🍞 |
| Grains | `simit` | Simit | Simit | 🥯 |
