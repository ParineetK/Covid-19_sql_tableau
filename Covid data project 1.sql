-- PROJECT 1

-- COVID DATA EXPLORATION AND VISUALISATION

-- -- DATA EXPLORATION ON COVID-19 DATA -- --

-- COVID-19 Data Exploration
-- Data Source: Our World in Data (CovidDeaths & CovidVaccinations)
-- Tools: MySQL
-- Focus: Global trends with a UK-specific deep dive



-- SECTION 1: DATABASES TO BE EXPLORED --



SELECT *
FROM PortfolioProject.CovidDeaths
ORDER BY 3, 4;


SELECT *
FROM PortfolioProject.CovidVaccinations
ORDER BY 3, 4;



-- SECTION 2: LOOKING AT THE CORE METRICS - CASES, DEATHS, POPULATION --

-- Death Percentage: The likelihood of dying if infected, divided by the country and date

SELECT
location,
date,
total_cases,
total_deaths,
(total_deaths / total_cases) * 100 AS DeathPercentage
FROM CovidDeaths
WHERE location = 'United Kingdom';



-- Same metric used on the United States

SELECT
location,
date,
total_cases,
total_deaths,
(total_deaths / total_cases) * 100 AS DeathPercentage
FROM CovidDeaths
WHERE location LIKE '%states%';



-- Infection Rate: looking at the percentage of population that is infected/ contracted COVID

-- The United States specifically looked at

SELECT
location,
date,
population,
total_cases,
(total_cases / population) * 100 AS PopWithCovid
FROM CovidDeaths
WHERE location LIKE '%states%';


-- SECTION 3: COUNTRY LEVEL COMPARISONS --

-- Looked at countries with the highest infection rate relative to the population

SELECT
location,
population,
MAX(total_cases) AS infection_count,
MAX((total_cases / population)) * 100 AS infectionRate
FROM CovidDeaths
GROUP BY location, population
ORDER BY infectionRate DESC;


-- Countries that had the highest death rate relative to population - Highest total death count
-- Note: filtering WHERE continent IS NOT NULL removes continent-level aggregates

SELECT
location,
population,
MAX(total_deaths) AS max_deaths
FROM CovidDeaths
WHERE continent IS NOT NULL
GROUP BY location, population
ORDER BY max_deaths DESC;

-- The United States recorded as the country with the highest death count

-- SECTION 4: BREAKDOWN BY CONTINENT --

-- When continent IS NULL, the location field contains continent-level rollups

SELECT
location,
MAX(total_deaths) AS max_deaths
FROM CovidDeaths
WHERE continent IS NULL
GROUP BY location
ORDER BY max_deaths DESC;

-- North America takes the lead with the highest total deaths
-- Oceania is at the bottom, with the fewest total deaths


-- Alternative: aggregate directly by continent column

SELECT
continent,
MAX(total_deaths) AS max_deaths
FROM CovidDeaths
WHERE continent IS NOT NULL
GROUP BY continent
ORDER BY max_deaths DESC;



-- SECTION 5: GLOBAL TOTALS --

-- Daily global cases and death counts with rolling death percentage

SELECT
date,
SUM(new_cases) AS total_cases_globally,
SUM(new_deaths) AS total_deaths_globally,
(SUM(new_deaths) / SUM(new_cases)) * 100 AS death_percentage
FROM CovidDeaths
WHERE continent IS NOT NULL
GROUP BY date
ORDER BY date;

-- Single row summary across the entire data set

SELECT
SUM(new_cases) AS total_cases_globally,
SUM(new_deaths) AS total_deaths_globally,
(SUM(new_deaths) / SUM(new_cases)) * 100 AS death_percentage
FROM CovidDeaths
WHERE continent IS NOT NULL;



-- SECTION 6: VACCINATION ROLLOUT - ROLLING COUNT --

-- Join deaths and vaccination databases; calculate running vaccination total per country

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


-- CTE: Calculate the rolling vaccination percentage of populations

WITH PopvsVac (continent, location, date, population, new_vaccinations, rolling_vaccinations) AS
(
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
WHERE dea.continent IS NOT NULL

)

SELECT
*,
(rolling_vaccinations / population) * 100 AS percentage_Vaccinated
FROM PopvsVac;


-- Temp table version of the same logic (useful for repeated downstream queries)

CREATE TEMPORARY TABLE PercentPopulationVaccinated
(

continent VARCHAR(255),
location VARCHAR(255),
date DATETIME,
population BIGINT,
new_vaccinations BIGINT,
rolling_vaccinations BIGINT
);



INSERT INTO PercentPopulationVaccinated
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

SELECT
*,
(rolling_vaccinations / population) * 100 AS population_vaccinated
FROM PercentPopulationVaccinated;


-- Persistent view for use in downstream visualisations (e.g. Tableau or Power BI)

CREATE VIEW PercentPopulationVaccinated AS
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



-- SECTION 7: UK DEEP DIVE - BASE VIEW --

-- Quick look at UK hospital and vaccination figures

SELECT
location,
date,
hosp_patients
FROM CovidDeaths
WHERE location = 'United Kingdom';

SELECT
location,
date,
people_vaccinated
FROM CovidVaccinations
WHERE location = 'United Kingdom';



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


-- SECTION 8: UK — DEATHS AND HOSPITAL PRESSURE vs VACCINATION STAGE --

-- Categorises each month by vaccination stage and compares deaths and hospital pressure
-- Pre-vaccination = no vaccinations recorded
-- Early rollout = fewer than 10 million doses administered
-- Post-vaccination = 10 million+ doses administered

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

-- Finding: As vaccination progressed, monthly deaths, hospital admissions,
-- and ICU occupancy all declined — consistent with vaccine effectiveness.
-- Note: other factors (seasonality, prior immunity, restrictions) also contributed.



-- SECTION 9: UK — STRINGENCY INDEX vs CASES AND DEATHS --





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
-- The index peaked at 87.5 in early 2021 during the second wave.
-- In January 2021, the UK recorded 32,745 deaths and 1,331,952 new cases.
-- By May 2021, deaths had fallen to 820 and cases to 72,264 — a ~97% drop,
-- coinciding with the early vaccine rollout.



-- SECTION 10: UK — DEATHS PER MILLION VACCINATIONS (EFFICIENCY METRIC) --

-- Measures how many deaths occurred per million vaccinations administered each month.
-- A falling ratio suggests vaccinations correlating with reduced mortality.
-- Caveat: this is a correlation metric - an association, not a direct causal measure.

WITH CTE_2 AS (
SELECT
DATE_FORMAT(dea.date, '%Y-%m') AS month,
SUM(vacc.new_vaccinations) AS monthly_vaccinations,
SUM(dea.new_deaths) AS monthly_deaths
FROM CovidDeaths dea
JOIN CovidVaccinations vacc
ON dea.location = vacc.location
AND dea.date = vacc.date
WHERE dea.location = 'United Kingdom'
GROUP BY month
ORDER BY month

)

SELECT
month,
monthly_vaccinations,
monthly_deaths,
ROUND((monthly_deaths / NULLIF(monthly_vaccinations, 0)) * 1000000, 2) AS deaths_per_million_Vaccinated
FROM CTE_2
ORDER BY month;

-- Finding: Deaths per million vaccinations fell from ~1,621 to ~63 over four months,
-- suggesting a strong correlation between vaccine uptake and reduced mortality.



-- SECTION 11: COUNTRY COMPARISON — UK, USA, INDIA, CHINA --

-- Compares infection rate, mortality rate, and vaccination rate across four major countries.
-- Note: total_vaccinations can exceed population due to booster doses,
-- so vaccination_rate values above 100% are possible and expected.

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
-- the UK recorded a relatively high infection and mortality rate.
-- However, the UK ranked highly on vaccination rate (~171% of population,
-- reflecting extensive booster programmes), suggesting a proactive rollout.



-- SECTION 12: DEMOGRAPHIC CONTEXT — AGE AND CARDIOVASCULAR RISK --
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

