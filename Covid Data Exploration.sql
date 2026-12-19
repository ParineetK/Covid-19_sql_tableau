-- PROJECT 1

-- COVID DATA EXPLORATION AND VISUALISATION

-- -- DATA EXPLORATION ON COVID-19 DATA -- --

-- COVID-19 Data Exploration
-- PROJECT 1: COVID-19 EXPLORATION 
-- Data source	: CovidDeaths, Covidvaccinations
-- Date range	: 1 January 2020 to 30 April 2021
-- Tool			: MySQL 
-- Focus		: Global trends with a UK deep dive    


-- SECTION 1: LOOKING AT THE CORE METRICS - CASES, DEATHS, POPULATION --

-- Death Percentage: The likelihood of dying if infected, divided by the country and date

SELECT
location,
date,
total_cases,
total_deaths,
(total_deaths / total_cases) * 100 AS case_fatality_pct
FROM CovidDeaths
WHERE location = 'United Kingdom'
ORDER BY date;

-- Infection Rate: looking at the percentage of population that is infected/ contracted COVID
-- The UK specifically looked at
SELECT
location,
date,
population,
total_cases,
(total_cases / population) * 100 AS infection_rate
FROM CovidDeaths
WHERE location LIKE '%kingdom%'
ORDER BY date;


-- SECTION 2: COUNTRY LEVEL COMPARISONS --
-- ** 'CONTINENT NOT NULL' removes the continent level summary rows 

-- Looked at countries with the highest infection rate 
SELECT
location,
population,
MAX(total_cases) AS infection_count,
MAX((total_cases / population)) * 100 AS infectionRate
FROM CovidDeaths
GROUP BY location, population
ORDER BY infectionRate DESC;
-- Finding: Andorra took the lead with 17.1 followed by Montenegro with 15.5 and Czechia with 15.2 

-- Countries that had the highest death count 
SELECT
location,
population,
MAX(total_deaths) AS max_deaths
FROM CovidDeaths
WHERE continent IS NOT NULL
GROUP BY location, population
ORDER BY max_deaths DESC;
-- Finding: The United States recorded as the country with the highest death count


-- SECTION 3: BREAKDOWN BY CONTINENT --

SELECT
location,
MAX(total_deaths) AS total_deaths
FROM CovidDeaths
WHERE continent IS NULL
AND location NOT IN ('World', 'European Union', 'International')
GROUP BY location
ORDER BY total_deaths DESC;

-- Finding:  Europe takes the lead with the highest total deaths of 1016750, followed by North America. 
-- Oceania is at the bottom, with the fewest total deaths.

-- SECTION 4: GLOBAL TOTALS --

-- Daily global cases and death counts with rolling death percentage
SELECT
date,
SUM(new_cases) AS total_cases_globally,
SUM(new_deaths) AS total_deaths_globally,
(SUM(new_deaths) / SUM(new_cases)) * 100 AS death_pct
FROM CovidDeaths
WHERE continent IS NOT NULL
GROUP BY date
ORDER BY date;

-- Single row summary across the entire data set
SELECT
SUM(new_cases) AS total_cases_globally,
SUM(new_deaths) AS total_deaths_globally,
(SUM(new_deaths) / SUM(new_cases)) * 100 AS death_pct
FROM CovidDeaths
WHERE continent IS NOT NULL;

-- Finding: Total cases globally: 150 million, total death globally: 3 million, death percentage: 2.11% 

-- SECTION 5: VACCINATION ROLLOUT - ROLLING COUNT --
-- Join deaths and vaccination databases; calculate running vaccination total per country


-- running total of vaccine doses per country

CREATE OR REPLACE VIEW VaccinationRollout AS
SELECT
dea.continent,
dea.location,
dea.date,
dea.population,
vacc.new_vaccinations,
SUM(vacc.new_vaccinations) OVER (PARTITION BY dea.location ORDER BY dea.date) AS rolling_vaccinations
FROM CovidDeaths dea
JOIN CovidVaccinations vacc
ON dea.location = vacc.location
AND dea.date = vacc.date
WHERE dea.continent IS NOT NULL;

--  Doses given per 100 people, over time
SELECT
    SUM(new_vaccinations) / SUM(CASE WHEN date = '2021-04-30' THEN population END) * 100 AS global_doses_per_100,
    SUM(CASE WHEN location = 'United Kingdom' THEN new_vaccinations END)
        / MAX(CASE WHEN location = 'United Kingdom' THEN population END) * 100 AS uk_doses_per_100
FROM VaccinationRollout;

-- Finding: By 30 April 2021, this running total reached about 12 doses per
-- 100 people across all countries combined, compared with about 68 in the UK.

-- SECTION 6: UK DEEP DIVE - BASE VIEW --
-- UK base view: monthly snapshot combining deaths, cases, hospital, ICU, and vaccination data

CREATE VIEW UK_Base AS
SELECT
DATE_FORMAT(dea.date, '%Y-%m') AS month,
dea.location,
dea.population,
dea.new_deaths,
dea.total_deaths,
dea.new_cases,
dea.hosp_patients,
dea.icu_patients,
vac.people_vaccinated
FROM CovidDeaths dea
JOIN CovidVaccinations vac
ON dea.location = vac.location
AND dea.date = vac.date
WHERE dea.continent IS NOT NULL
AND dea.location = 'United Kingdom';


-- SECTION 7: UK — DEATHS AND HOSPITAL PRESSURE vs VACCINATION STAGE --

-- Categorises each month by vaccination stage and compares deaths and hospital pressure
-- Pre-vaccination = no vaccinations recorded
-- Early rollout = fewer than 10 million people vaccinated
-- Post-vaccination = 10 million+ people vaccinated

WITH CTE_1 AS
(
SELECT
month,
ROUND(SUM(new_deaths), 1) AS monthly_deaths,
ROUND(AVG(hosp_patients), 2) AS avg_hospPatients,
ROUND(AVG(icu_patients), 2) AS avg_icuPatients,
MAX(people_vaccinated) AS max_vaccinated
FROM UK_Base
GROUP BY month

)

SELECT
*,
CASE
WHEN max_vaccinated IS NULL THEN 'pre-vaccination'
WHEN max_vaccinated < 10000000 THEN 'early rollout'
ELSE 'post-vaccination'
END AS vaccination_presence
FROM CTE_1;

-- Finding: As vaccination progressed, monthly deaths, hospital patients,
-- and ICU occupancy all declined — consistent with vaccine effectiveness.
-- ** other factors (seasonality, prior immunity, restrictions) also contributed.

-- SECTION 8: UK — STRINGENCY INDEX vs CASES AND DEATHS --

-- Tracks how government restriction levels tracked alongside case and death counts
SELECT
DATE_FORMAT(dea.date, '%Y-%m') AS month,
ROUND(AVG(vacc.stringency_index), 1) AS Avg_stringency,
ROUND(SUM(dea.new_deaths), 0) AS total_deaths,
SUM(dea.new_cases) AS total_cases
FROM CovidDeaths dea
JOIN CovidVaccinations vacc
ON dea.location = vacc.location
AND dea.date = vacc.date
WHERE dea.location = 'United Kingdom'
GROUP BY month
ORDER BY month;

-- Finding: The UK stringency index closely tracked case and death trends.
-- Restrictions tightened as numbers rose and relaxed as they fell.
-- The index peaked at monthly average of 87.5 in February 2021.
-- In January to April 2021, the UK recorded 32,745 deaths which fell to 820 which is a ~97% drop.
-- and cases during that period went from a high 1,331,952 to 72,264,
-- coinciding with the early vaccine rollout.


-- SECTION 9: COUNTRY COMPARISON — UK, USA, INDIA, CHINA --

-- Compares infection rate, mortality rate, and vaccination rate across four major countries.
WITH CTE_3 AS (

SELECT
dea.location,
dea.population,
MAX(dea.total_deaths) AS total_deaths,
MAX(dea.total_cases) AS total_cases,
MAX(vacc.total_vaccinations) AS total_vaccinations,
-- mortality rate
(MAX(dea.total_deaths) / dea.population) * 100 AS mortality_rate,
-- infection rate
(MAX(dea.total_cases) / dea.population) * 100 AS infection_rate,
-- vaccination rate
(MAX(vacc.total_vaccinations) / dea.population) * 100 AS vaccination_rate
FROM CovidDeaths dea
JOIN CovidVaccinations vacc
ON dea.location = vacc.location
AND dea.date = vacc.date
WHERE dea.location IN ('United Kingdom', 'United States', 'India', 'China')
GROUP BY dea.location, dea.population

)

SELECT
location,
vaccination_rate,
infection_rate,
mortality_rate,
RANK() OVER(ORDER BY vaccination_rate DESC) AS vaccination_ranking,
RANK() OVER(ORDER BY infection_rate DESC) AS infection_ranking,
RANK() OVER(ORDER BY mortality_rate DESC) AS mortality_ranking
FROM CTE_3;

-- Finding: Despite having a smaller population than the US, India, or China,
-- the UK recorded the highest mortality rate (0.19%)
-- and second highest infection rate (6.5%, behind the US at 9.8%) 
-- However, the UK ranked highly on vaccination rate (~72% of population,
-- reflecting extensive booster programmes), suggesting a proactive rollout.


-- SECTION 10: DEMOGRAPHIC CONTEXT — AGE AND CARDIOVASCULAR RISK --

-- Pulls median age, proportion aged 65+, and cardiovascular death rate per country.
-- Useful for contextualising why mortality rates differed between countries.
SELECT
location,
MAX(median_age) AS median_age,
MAX(aged_65_older) AS aged_65_older,
MAX(cardiovasc_death_rate) AS cardiovasc_rate
FROM CovidVaccinations
WHERE location IN ('United Kingdom', 'United States', 'India', 'China')
GROUP BY location;


